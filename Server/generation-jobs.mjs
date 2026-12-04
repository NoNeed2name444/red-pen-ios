import { createCipheriv, createDecipheriv, createHash, randomBytes } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { DatabaseSync } from "node:sqlite";
import { StudyError } from "./opus.mjs";

const day = 86_400_000;

// One worker per persistent volume, the same deployment model as the account store.
export class GenerationJobs {
  constructor({ directory, keyFile, execute, available, now = Date.now }) {
    this.execute = execute;
    this.available = available;
    this.now = now;
    this.controllers = new Map();
    this.key = keyFile ? readFileSync(keyFile) : randomBytes(32);
    if (directory) {
      mkdirSync(directory, { recursive: true, mode: 0o700 });
      const legacyKey = join(directory, "generation.key");
      if (keyFile) {
        if (existsSync(legacyKey) && !this.key.equals(readFileSync(legacyKey))) {
          throw new Error("The mounted generation key does not match the existing volume key.");
        }
      } else {
        try { writeFileSync(legacyKey, this.key, { flag: "wx", mode: 0o600, flush: true }); }
        catch (error) { if (error.code !== "EEXIST") throw error; }
        this.key = readFileSync(legacyKey);
      }
    }
    if (this.key.length !== 32) throw new Error("Invalid generation storage key.");
    this.db = new DatabaseSync(directory ? join(directory, "generation.sqlite") : ":memory:");
    this.db.exec(`PRAGMA journal_mode=WAL;
      CREATE TABLE IF NOT EXISTS jobs (
        id TEXT PRIMARY KEY, owner TEXT NOT NULL, state TEXT NOT NULL, modified INTEGER NOT NULL,
        input BLOB, output BLOB, error TEXT, attempts INTEGER NOT NULL DEFAULT 0, eligible INTEGER DEFAULT 0
      );
      CREATE INDEX IF NOT EXISTS jobs_state_time ON jobs(state, modified);
      CREATE TABLE IF NOT EXISTS daily_usage (
        day INTEGER NOT NULL, bucket TEXT NOT NULL, count INTEGER NOT NULL,
        PRIMARY KEY(day, bucket)
      );
      UPDATE jobs SET state='queued' WHERE state IN ('writing','checking');`);
    this.timer = setInterval(() => this.pump(), 1000).unref();
  }

  usage(bucket) {
    const today = Math.floor(this.now() / day);
    return this.db.prepare("SELECT count FROM daily_usage WHERE day=? AND bucket=?").get(today, bucket)?.count ?? 0;
  }

  countUsage(bucket) {
    const today = Math.floor(this.now() / day);
    this.db.prepare("INSERT INTO daily_usage(day,bucket,count) VALUES(?,?,1) ON CONFLICT(day,bucket) DO UPDATE SET count=count+1")
      .run(today, bucket);
  }

  seal(value) {
    const iv = randomBytes(12);
    const cipher = createCipheriv("aes-256-gcm", this.key, iv);
    const data = Buffer.concat([cipher.update(JSON.stringify(value)), cipher.final()]);
    return Buffer.concat([iv, cipher.getAuthTag(), data]);
  }

  open(value) {
    const bytes = Buffer.from(value);
    const cipher = createDecipheriv("aes-256-gcm", this.key, bytes.subarray(0, 12));
    cipher.setAuthTag(bytes.subarray(12, 28));
    return JSON.parse(Buffer.concat([cipher.update(bytes.subarray(28)), cipher.final()]));
  }

  handle(id, auth, method, input) {
    if (!/^Bearer [A-Fa-f0-9-]{36,80}$/.test(auth ?? "")) throw new StudyError(401, "Missing draft access key.");
    const owner = createHash("sha256").update(auth).digest("hex");
    const row = this.db.prepare("SELECT owner, state, output, error FROM jobs WHERE id=?").get(id);
    if (row && row.owner !== owner) throw new StudyError(404, "Draft not found.");
    if (method === "DELETE") {
      if (row) {
        this.db.prepare("UPDATE jobs SET state='discarded', input=NULL, output=NULL, error=NULL, modified=? WHERE id=?").run(this.now(), id);
        this.controllers.get(id)?.abort();
      } else {
        // A cancelled background upload can still reach the service after DELETE.
        if (this.db.prepare("SELECT count(*) AS n FROM jobs WHERE state='discarded'").get().n >= 4096)
          throw new StudyError(429, "Please retry removing the draft.");
        this.db.prepare("INSERT INTO jobs(id,owner,state,modified) VALUES(?,?,'discarded',?)").run(id, owner, this.now());
      }
      return { state: "discarded" };
    }
    if (row) {
      if (row.state === "discarded") throw new StudyError(410, "This draft was removed.");
      return { state: row.state, ...(row.error && { error: row.error }),
        ...(method === "GET" && row.output && { result: this.open(row.output) }) };
    }
    if (method !== "PUT") throw new StudyError(404, "Draft not found.");
    if (this.db.prepare("SELECT count(*) AS n FROM jobs WHERE input IS NOT NULL").get().n >= 48)
      throw new StudyError(429, "The generation queue is full. Try again shortly.");
    this.db.prepare("INSERT INTO jobs(id,owner,state,modified,input) VALUES(?,?,'queued',?,?)")
      .run(id, owner, this.now(), this.seal(input));
    setImmediate(() => this.pump());
    return { state: "queued" };
  }

  pump() {
    if (this.closed) return;
    const now = this.now();
    this.db.prepare("DELETE FROM daily_usage WHERE day < ?").run(Math.floor(now / day) - 1);
    this.db.prepare("DELETE FROM jobs WHERE state IN ('ready','failed','discarded') AND modified < ?").run(now - 7 * day);
    const expired = this.db.prepare(`UPDATE jobs SET state='failed', input=NULL, error=?, modified=?
      WHERE input IS NOT NULL AND modified < ? RETURNING id`)
      .all("This draft expired before generation finished.", now, now - 7 * day);
    for (const { id } of expired) this.controllers.get(id)?.abort();
    while (this.controllers.size < 2 && this.available()) {
      const row = this.db.prepare("SELECT id,input,attempts FROM jobs WHERE state='queued' AND eligible<=? ORDER BY modified,id LIMIT 1").get(now);
      if (!row) return;
      this.db.prepare("UPDATE jobs SET state='writing', attempts=attempts+1 WHERE id=?").run(row.id);
      const controller = new AbortController();
      this.controllers.set(row.id, controller);
      void this.run(row, controller);
    }
  }

  async run(row, controller) {
    try {
      const result = await this.execute(this.open(row.input), controller.signal, () => {
        if (!this.closed && !controller.signal.aborted)
          this.db.prepare("UPDATE jobs SET state='checking' WHERE id=?").run(row.id);
      });
      if (!this.closed && !controller.signal.aborted)
        this.db.prepare("UPDATE jobs SET state='ready', output=?, input=NULL, modified=? WHERE id=?").run(this.seal(result), this.now(), row.id);
    } catch (error) {
      if (!this.closed && !controller.signal.aborted) {
        const transient = [429, 502, 504, 529].includes(error.status) || ["TypeError","TimeoutError"].includes(error.name);
        if (transient && row.attempts < 2 && !error.message.includes("allowance")) {
          this.db.prepare("UPDATE jobs SET state='queued', eligible=? WHERE id=?").run(this.now()+5000*(row.attempts+1), row.id);
        } else {
          const message = error instanceof StudyError ? error.message : "The assistant could not finish this draft. Try again.";
          this.db.prepare("UPDATE jobs SET state='failed', error=?, input=NULL, modified=? WHERE id=?").run(message, this.now(), row.id);
        }
      }
    } finally {
      this.controllers.delete(row.id);
      if (!this.closed) setImmediate(() => this.pump());
    }
  }

  close() {
    this.closed = true;
    clearInterval(this.timer);
    for (const controller of this.controllers.values()) controller.abort();
    this.db.close();
  }
}
