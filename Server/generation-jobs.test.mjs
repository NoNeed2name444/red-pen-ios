import assert from "node:assert/strict";
import test from "node:test";
import { mkdtemp, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { randomUUID } from "node:crypto";
import { GenerationJobs } from "./generation-jobs.mjs";
import { createStudyServer } from "./server.mjs";
import { extractGeminiRequest, providerFixture } from "../ci/study-test-server.mjs";

const auth = () => "Bearer " + randomUUID() + randomUUID();
const pause = ms => new Promise(resolve => setTimeout(resolve, ms));
async function until(read, condition) {
  for (let i = 0; i < 200; i++) {
    const value = await read();
    if (condition(value)) return value;
    await pause(10);
  }
  assert.fail("Timed out waiting for job state");
}

test("a detached study request completes verification once and only its owner can retrieve it", async t => {
  let calls = 0;
  let finish;
  const gate = new Promise(resolve => { finish = resolve; });
  const server = createStudyServer({ apiKey: "fixture-only", verifyGenerated: false, send: async (url, request) => {
    if (extractGeminiRequest(url, request).fields.cards) { calls++; await gate; }
    return providerFixture(url, request);
  } });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  t.after(() => { finish(); server.close(); });
  const base = "http://127.0.0.1:" + server.address().port;
  const path = base + "/v1/generation-jobs/" + randomUUID();
  const headers = { "content-type":"application/json", authorization: auth() };
  const put = () => fetch(path, { method:"PUT", headers, body:JSON.stringify({task:"generate",mode:"anki",input:"Study anatomy"}) });
  assert.equal((await put()).status, 202);
  await until(() => calls, calls => calls === 1);
  assert.equal((await put()).status, 202);
  assert.equal((await fetch(path, {headers:{authorization:auth()}})).status, 404);
  assert.equal((await fetch(base + "/v1/study", {method:"POST", headers, body:JSON.stringify({ task:"ask",input:"Study anatomy" })})).status, 200);
  const state = async () => (await fetch(path, { headers })).json();
  assert.equal((await state()).state, "writing");
  finish();
  const { result } = await until(state, row => row.state === "ready");
  assert.equal(result.model, "gemini-3.5-flash-lite");
  assert.equal(result.orchestratorModel, "gemini-4-neon");
  assert.equal(result.reviewModel, "gemini-4-neon");
  assert.ok(result.verification.length > 0);
  assert.equal(result.draft.cards.length, result.verification.length);
  assert.equal(calls, 1);
  await fetch(path, {method:"DELETE", headers});
  assert.equal((await put()).status, 410);
});

test("queued and interrupted work resume after a worker restart, and a completed result survives another restart", async t => {
  const directory = await mkdtemp(join(tmpdir(), "study-job-"));
  const id = randomUUID(), owner = auth();
  let queue;
  t.after(async () => { queue?.close(); await rm(directory,{force:true,recursive:true}); });
  queue = new GenerationJobs({directory, available:()=>true, execute:(_input,signal,checking) => {
    checking();
    return new Promise((_,reject) => signal.addEventListener("abort",()=>reject(signal.reason),{once:true}));
  }});
  queue.handle(id,owner,"PUT",{input:"A study topic"});
  await until(()=>queue.handle(id,owner,"GET"), r=>r.state === "checking");
  queue.close();
  let calls = 0;
  const start = () => new GenerationJobs({directory,available:()=>true,execute:async input=>{ calls++; return input; }});
  queue = start(); queue.pump();
  await until(()=>queue.handle(id,owner,"GET"), r=>r.state === "ready");
  queue.close();queue=start();queue.pump();
  assert.deepEqual(queue.handle(id,owner,"GET").result,{input:"A study topic"});
  assert.equal(calls,1);
});

test("cancellation before upload creates a durable tombstone and a transient provider error is retried", async t => {
  let time = 0, calls = 0;
  const queue = new GenerationJobs({
    now: () => time, available: () => true,
    async execute() {
      if (++calls === 1) throw new TypeError("Network unavailable");
      return { draft: "Checked" };
    }
  });
  t.after(() => queue.close());
  const owner = auth(), removed = randomUUID();
  queue.handle(removed, owner, "DELETE");
  assert.throws(() => queue.handle(removed, owner, "PUT", {}), { status: 410 });
  const id = randomUUID();
  queue.handle(id, owner, "PUT", {});
  queue.pump();
  await until(() => queue.handle(id, owner, "GET"), job => job.state === "queued" && calls === 1);
  queue.pump();
  assert.equal(calls, 1);
  time += 6000;
  queue.pump();
  await until(() => queue.handle(id, owner, "GET"), job => job.state === "ready");
  assert.equal(calls, 2);
});

test("draft retention expires queued and active work from intake time", async t => {
  let time = 0;
  let interrupted = false;
  let allowed = true;
  const queue = new GenerationJobs({
    now: () => time, available: () => allowed,
    execute: (_input, signal) => new Promise((_, reject) => {
      signal.addEventListener("abort", () => { interrupted = true; reject(signal.reason); }, { once: true });
    })
  });
  t.after(() => queue.close());
  const owner = auth();
  const running = randomUUID(), queued = randomUUID();
  queue.handle(running, owner, "PUT", { input: "Study sample" });
  queue.pump();
  assert.equal(queue.handle(running, owner, "GET").state, "writing");
  allowed = false;
  queue.handle(queued, owner, "PUT", { input: "Queued sample" });
  time = 7 * 86_400_000 + 1;
  queue.pump();
  for (const id of [running, queued]) {
    const expired = queue.handle(id, owner, "GET");
    assert.equal(expired.state, "failed");
    assert.match(expired.error, /expired/);
    assert.equal(expired.result, undefined);
  }
  assert.ok(interrupted);
});
