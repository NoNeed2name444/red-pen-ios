import {
  createCipheriv, createDecipheriv, createHash, createPrivateKey, createPublicKey,
  randomBytes, scrypt as scryptCallback, sign, timingSafeEqual, verify
} from "node:crypto";
import { mkdir, readFile, rename, rm, writeFile } from "node:fs/promises";
import { dirname } from "node:path";
import { pathToFileURL } from "node:url";
import { promisify } from "node:util";

const scrypt = promisify(scryptCallback);
const scryptParams = { N: 16384, r: 8, p: 1 };
const dummySalt = randomBytes(16);
const appleIssuer = "https://appleid.apple.com";
const minute = 60_000;
const sessionLifetime = 180 * 24 * 60 * minute;
const librarySize = 12_000_000;
const emptyStore = () => ({ accounts: {}, credentials: {}, sessions: {}, tickets: [] });
const base64URL = value => Buffer.from(value).toString("base64url");
const digest = value => createHash("sha256").update(value).digest("hex");
const secret = () => randomBytes(32).toString("base64url");
const pairAlphabet = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";

async function derivePasswordKey(password, salt) {
  return scrypt(password.normalize("NFKC"), salt, 64, scryptParams);
}

function normalizedEmail(raw) {
  const email = typeof raw === "string" ? raw.trim().toLowerCase() : "";
  if (!email || email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(email)) {
    throw new AccountError(400, "Enter a valid email address.");
  }
  return email;
}

function validatedPassword(raw) {
  if (typeof raw !== "string" || raw.length < 8 || raw.length > 128 || Buffer.byteLength(raw, "utf8") > 256) {
    throw new AccountError(400, "Use a password between 8 and 128 characters.");
  }
  return raw;
}

function sanitizedField(raw, max) {
  if (raw === undefined || raw === null) return "";
  if (typeof raw !== "string") throw new AccountError(400, "Profile fields must be text.");
  const cleaned = raw.replace(/[\u0000-\u001F\u007F]/g, "").trim();
  if (cleaned.length > max) throw new AccountError(400, `Keep profile fields under ${max} characters.`);
  return cleaned;
}

class AccountError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

class AccountStore {
  #state;
  #queue = Promise.resolve();

  constructor(path, key) {
    this.path = path;
    this.key = key;
  }

  async #load() {
    if (this.#state) return this.#state;
    try {
      const bytes = await readFile(this.path);
      const decipher = createDecipheriv("aes-256-gcm", this.key, bytes.subarray(0, 12));
      decipher.setAuthTag(bytes.subarray(12, 28));
      const raw = Buffer.concat([decipher.update(bytes.subarray(28)), decipher.final()]);
      this.#state = JSON.parse(raw.toString());
      this.#state.credentials ??= {};
    } catch (error) {
      if (error.code !== "ENOENT") throw error;
      this.#state = emptyStore();
    }
    return this.#state;
  }

  async #write(state) {
    const iv = randomBytes(12);
    const cipher = createCipheriv("aes-256-gcm", this.key, iv);
    const encrypted = Buffer.concat([cipher.update(JSON.stringify(state)), cipher.final()]);
    const temporary = this.path + "." + secret();
    try {
      await mkdir(dirname(this.path), { recursive: true, mode: 0o700 });
      await writeFile(temporary, Buffer.concat([iv, cipher.getAuthTag(), encrypted]), {
        mode: 0o600, flag: "wx", flush: true
      });
      await rename(temporary, this.path);
      this.#state = state;
    } finally {
      await rm(temporary, { force: true }).catch(() => {});
    }
  }

  run(write, work) {
    const operation = this.#queue.then(async () => {
      const stored = await this.#load();
      const state = write ? structuredClone(stored) : stored;
      const value = await work(state);
      if (write) await this.#write(state);
      return value;
    });
    this.#queue = operation.catch(() => {});
    return operation;
  }
}

function configuredApple(apple) {
  if (![apple?.clientId, apple?.teamId, apple?.keyId, apple?.privateKey].every(value => typeof value === "string" && value.trim())) return null;
  const privateKey = createPrivateKey(apple.privateKey.replaceAll("\\n", "\n"));
  if (privateKey.asymmetricKeyType !== "ec" || privateKey.asymmetricKeyDetails?.namedCurve !== "prime256v1") {
    throw new Error("APPLE_PRIVATE_KEY must be an Apple Sign in with Apple P-256 key.");
  }
  return { ...apple, privateKey };
}

function appleProvider(apple, send, now) {
  let cachedKeys;
  let keyFetch;
  async function findKey(kid) {
    if (!cachedKeys || cachedKeys.expires < now()) {
      keyFetch ??= (async () => {
        const response = await send(appleIssuer + "/auth/keys", { signal: AbortSignal.timeout(12_000) });
        if (!response.ok) throw new AccountError(503, "Apple sign-in is temporarily unavailable.");
        const content = await response.json();
        if (!Array.isArray(content.keys)) throw new AccountError(503, "Apple sign-in is temporarily unavailable.");
        return { keys: content.keys, expires: now() + 15 * minute };
      })();
      try { cachedKeys = await keyFetch; }
      finally { keyFetch = null; }
    }
    const key = cachedKeys.keys.find(value => value.kid === kid && value.kty === "RSA" && value.alg === "RS256");
    if (!key) throw new AccountError(401, "Apple didn’t confirm this sign-in. Try again.");
    return createPublicKey({ key, format: "jwk" });
  }

  async function claims(token, nonce) {
    if (typeof token !== "string" || token.length > 10_000) throw new AccountError(400, "The Apple sign-in credential is missing.");
    const sections = token.split(".");
    try {
      if (sections.length !== 3 || !sections.every(part => /^[a-zA-Z0-9_-]+$/.test(part))) throw new Error("JWT format");
      const [header, body, signature] = sections;
      const algorithm = JSON.parse(Buffer.from(header, "base64url").toString());
      const value = JSON.parse(Buffer.from(body, "base64url").toString());
      if (algorithm.alg !== "RS256" || typeof algorithm.kid !== "string" ||
          !verify("RSA-SHA256", Buffer.from(header + "." + body), await findKey(algorithm.kid), Buffer.from(signature, "base64url"))) {
        throw new Error("JWT signature");
      }
      const seconds = Math.floor(now() / 1000);
      if (value.iss !== appleIssuer || value.aud !== apple.clientId || !Number.isSafeInteger(value.exp) || value.exp <= seconds ||
          !Number.isSafeInteger(value.iat) || value.iat > seconds + 120 ||
          typeof value.sub !== "string" || !value.sub || value.sub.length > 256 ||
          (nonce !== undefined && value.nonce !== nonce)) throw new Error("JWT claims");
      return value;
    } catch (error) {
      if (error instanceof AccountError) throw error;
      throw new AccountError(401, "Apple didn’t confirm this sign-in. Try again.");
    }
  }

  function clientSecret() {
    const seconds = Math.floor(now() / 1000);
    const header = base64URL(JSON.stringify({ alg: "ES256", kid: apple.keyId }));
    const value = base64URL(JSON.stringify({
      iss: apple.teamId, iat: seconds, exp: seconds + 300, aud: appleIssuer, sub: apple.clientId
    }));
    const signature = sign("sha256", Buffer.from(header + "." + value), {
      key: apple.privateKey, dsaEncoding: "ieee-p1363"
    });
    return header + "." + value + "." + signature.toString("base64url");
  }

  async function request(operation, fields) {
    const body = new URLSearchParams({ client_id: apple.clientId, client_secret: clientSecret(), ...fields });
    return send(appleIssuer + "/auth/" + operation, {
      method: "POST", body, signal: AbortSignal.timeout(12_000),
      headers: { "content-type": "application/x-www-form-urlencoded" }
    });
  }

  return {
    async signIn(identityToken, authorizationCode, nonce) {
      if (typeof authorizationCode !== "string" || !authorizationCode || authorizationCode.length > 4096) {
        throw new AccountError(400, "The Apple authorization code is missing.");
      }
      const identity = await claims(identityToken, nonce);
      const exchanged = await request("token", { code: authorizationCode, grant_type: "authorization_code" });
      if (!exchanged.ok) throw new AccountError(401, "Apple couldn’t complete sign-in. Try again.");
      const tokens = await exchanged.json();
      const serverIdentity = await claims(tokens.id_token);
      if (identity.sub !== serverIdentity.sub || typeof tokens.refresh_token !== "string" || tokens.refresh_token.length > 8192 ||
          !tokens.refresh_token) throw new AccountError(401, "The Apple credentials didn’t match.");
      return { id: digest(apple.clientId + ":" + identity.sub), refreshToken: tokens.refresh_token };
    },
    async revoke(refreshToken) {
      const response = await request("revoke", { token: refreshToken, token_type_hint: "refresh_token" });
      if (!response.ok) throw new AccountError(502, "Apple couldn’t disconnect this account. Try again shortly.");
    }
  };
}

function json(res, status, payload) {
  if (res.destroyed) return;
  res.writeHead(status, {
    "content-type": "application/json; charset=utf-8",
    "cache-control": "no-store",
    "x-content-type-options": "nosniff",
    "x-frame-options": "DENY",
    "referrer-policy": "no-referrer",
    "cross-origin-resource-policy": "same-origin"
  });
  res.end(JSON.stringify(payload));
}

async function readJSON(req, limit = 24_000) {
  if (!req.headers["content-type"]?.toLowerCase().startsWith("application/json")) {
    throw new AccountError(415, "Send JSON for this request.");
  }
  let bytes = 0;
  const chunks = [];
  for await (const chunk of req) {
    bytes += chunk.length;
    if (bytes > limit) throw new AccountError(413, "The library exceeds the sync limit.");
    chunks.push(chunk);
  }
  try {
    const value = JSON.parse(Buffer.concat(chunks).toString("utf8"));
    if (!value || Array.isArray(value) || typeof value !== "object") throw new Error("object required");
    return value;
  } catch { throw new AccountError(400, "The request could not be read."); }
}

function authenticated(req, state, now) {
  const match = /^Bearer ([a-zA-Z0-9_-]{43})$/.exec(req.headers.authorization ?? "");
  const key = match && digest(match[1]);
  const session = key && state.sessions[key];
  const account = session && state.accounts[session.accountId];
  if (!account || session.expires <= now) throw new AccountError(401, "Your sign-in expired. Sign in again.");
  return { account, session, key };
}

function newSession(state, accountId, now) {
  for (const [key, session] of Object.entries(state.sessions)) {
    if (session.expires <= now) delete state.sessions[key];
  }
  const token = secret();
  const expires = now + sessionLifetime;
  state.sessions[digest(token)] = { accountId, expires };
  return { token, accountId, expires };
}

function randomPairCode() {
  return [...randomBytes(12)].map(value => pairAlphabet[value & 31]).join("");
}

function validLibrary(value) {
  if (typeof value !== "string" || !value || value.length > librarySize ||
      !/^[a-zA-Z0-9+/]+={0,2}$/.test(value) || value.length % 4) return false;
  try {
    const backup = JSON.parse(Buffer.from(value, "base64").toString());
    return backup?.version === 1 && Array.isArray(backup.folders) && Array.isArray(backup.questions) &&
      Array.isArray(backup.materials) && backup.activity !== null && typeof backup.activity === "object" && !Array.isArray(backup.activity);
  } catch { return false; }
}

function technicalDetails(value) {
  if (value === undefined) return undefined;
  const version = /^[0-9A-Za-z.-]{1,30}$/;
  const count = number => Number.isSafeInteger(number) && number >= 0 && number <= 10_000;
  if (!value || typeof value.appVersion !== "string" || typeof value.systemVersion !== "string" ||
      !version.test(value.appVersion) || !version.test(value.systemVersion) ||
      !count(value.crashCount) || !count(value.hangCount)) {
    throw new AccountError(400, "The diagnostic summary couldn’t be read.");
  }
  return { appVersion: value.appVersion, systemVersion: value.systemVersion,
    crashCount: value.crashCount, hangCount: value.hangCount };
}

const apiRoutes = new Set([
  "/v1/account/config", "/v1/account/register", "/v1/account/login",
  "/v1/account/apple/challenge", "/v1/account/apple", "/v1/account",
  "/v1/account/session/end", "/v1/account/pair", "/v1/account/pair/redeem",
  "/v1/account/library", "/v1/support"
]);

export function createAccountHandler(options) {
  const storageKey = Buffer.from(options?.storageKey ?? "", "base64");
  const store = options?.storagePath && storageKey.length === 32 ? new AccountStore(options.storagePath, storageKey) : null;
  const now = options?.now ?? Date.now;
  const apple = store && configuredApple(options?.apple);
  const provider = apple && appleProvider(apple, options?.fetch ?? fetch, now);
  const challenges = new Map();
  const codes = new Map();
  const limits = new Map();

  function prune() {
    const time = now();
    for (const [key, value] of challenges) if (value.expires <= time) challenges.delete(key);
    for (const [key, value] of codes) if (value.expires <= time) codes.delete(key);
    for (const [key, value] of limits) if (value.expires <= time) limits.delete(key);
  }

  function take(req, operation, max, window = minute, subject = "") {
    const address = subject || (req.socket.remoteAddress ?? "unknown");
    const key = operation + ":" + address;
    const current = limits.get(key);
    if (!current && limits.size >= 2048) {
      prune();
      if (limits.size >= 2048) limits.delete(limits.keys().next().value);
    }
    const limit = current && current.expires > now() ? current : { count: 0, expires: now() + window };
    if (limit.count >= max) throw new AccountError(429, "Too many requests. Try again shortly.");
    limit.count++;
    limits.set(key, limit);
  }

  async function dispatch(req) {
    const path = req.url;
    const method = req.method;
    if (path === "/v1/account/config" && method === "GET") {
      return { signInWithApple: !!provider, passwordAuth: !!store, pairing: !!store, support: !!store };
    }
    if (!store) throw new AccountError(503, "The shared server hasn’t configured accounts and support.");
    prune();
    if (path === "/v1/account/register" && method === "POST") {
      take(req, "account.register", 10, 5 * minute);
      const body = await readJSON(req);
      const email = normalizedEmail(body.email);
      const password = validatedPassword(body.password);
      const displayName = sanitizedField(body.displayName, 80);
      const studyStage = sanitizedField(body.studyStage, 40);
      const emailKey = digest("credential:" + email);
      const salt = randomBytes(16);
      const derived = await derivePasswordKey(password, salt);
      return store.run(true, state => {
        state.credentials ??= {};
        if (state.credentials[emailKey] && state.accounts[state.credentials[emailKey].accountId]) {
          throw new AccountError(409, "An account with this email already exists. Sign in instead.");
        }
        const accountId = digest("email:" + emailKey + ":" + secret());
        const profile = { email, ...(displayName ? { displayName } : {}), ...(studyStage ? { studyStage } : {}) };
        state.credentials[emailKey] = { accountId, salt: salt.toString("hex"), hash: derived.toString("hex") };
        state.accounts[accountId] = { revision: 0, library: null, profile };
        return { ...newSession(state, accountId, now()), profile };
      });
    }
    if (path === "/v1/account/login" && method === "POST") {
      take(req, "account.login", 16);
      const body = await readJSON(req);
      const email = normalizedEmail(body.email);
      const password = validatedPassword(body.password);
      const emailKey = digest("credential:" + email);
      take(req, "account.login.id", 10, 5 * minute, emailKey);
      const record = await store.run(false, state => state.credentials?.[emailKey] ?? null);
      const salt = record ? Buffer.from(record.salt, "hex") : dummySalt;
      const derived = await derivePasswordKey(password, salt);
      const expected = record ? Buffer.from(record.hash, "hex") : Buffer.alloc(64);
      if (!record || expected.length !== derived.length || !timingSafeEqual(derived, expected)) {
        throw new AccountError(401, "Incorrect email or password.");
      }
      return store.run(true, state => {
        const current = state.credentials?.[emailKey];
        const account = current && state.accounts[current.accountId];
        if (!account) throw new AccountError(401, "Incorrect email or password.");
        return { ...newSession(state, current.accountId, now()), ...(account.profile ? { profile: account.profile } : {}) };
      });
    }
    if (path === "/v1/account/apple/challenge" && method === "POST") {
      if (!provider) throw new AccountError(503, "Apple sign-in hasn’t been configured.");
      take(req, "apple.challenge", 24);
      const id = secret();
      const nonce = secret();
      challenges.set(id, { nonce, expires: now() + 5 * minute });
      return { id, nonce };
    }
    if (path === "/v1/account/apple" && method === "POST") {
      if (!provider) throw new AccountError(503, "Apple sign-in hasn’t been configured.");
      take(req, "apple.login", 20);
      const body = await readJSON(req);
      const challenge = typeof body.challengeId === "string" ? challenges.get(body.challengeId) : null;
      if (!challenge || challenge.expires <= now()) throw new AccountError(401, "Apple sign-in expired. Start again.");
      challenges.delete(body.challengeId);
      const linked = await provider.signIn(body.identityToken, body.authorizationCode, challenge.nonce);
      return store.run(true, state => {
        const account = state.accounts[linked.id] ?? { revision: 0, library: null };
        account.refreshToken = linked.refreshToken;
        state.accounts[linked.id] = account;
        return newSession(state, linked.id, now());
      });
    }
    if (path === "/v1/account" && method === "GET") {
      return store.run(false, state => {
        const { account, session } = authenticated(req, state, now());
        return { accountId: session.accountId, ...(account.profile ? { profile: account.profile } : {}) };
      });
    }
    if (path === "/v1/account/session/end" && method === "POST") {
      return store.run(true, state => {
        const { key } = authenticated(req, state, now());
        delete state.sessions[key];
        for (const [code, record] of codes) if (record.sessionKey === key) codes.delete(code);
        return { ok: true };
      });
    }
    if (path === "/v1/account/pair" && method === "POST") {
      take(req, "pair.create", 24);
      return store.run(false, state => {
        const { session, key } = authenticated(req, state, now());
        const code = randomPairCode();
        for (const [prior, record] of codes) if (record.sessionKey === key) codes.delete(prior);
        const expires = now() + 5 * minute;
        codes.set(digest(code), { accountId: session.accountId, sessionKey: key, expires });
        return { code, expires };
      });
    }
    if (path === "/v1/account/pair/redeem" && method === "POST") {
      take(req, "pair.redeem", 12);
      const body = await readJSON(req);
      const code = typeof body.code === "string" ? body.code.toUpperCase().replace(/[\s-]/g, "") : "";
      if (!/^[0-9A-HJKMNP-TV-Z]{12}$/.test(code)) throw new AccountError(400, "Enter the 12-character pairing code.");
      return store.run(true, state => {
        const key = digest(code);
        const pairing = codes.get(key);
        if (!pairing || pairing.expires <= now() || !state.accounts[pairing.accountId] ||
            state.sessions[pairing.sessionKey]?.expires <= now() || !state.sessions[pairing.sessionKey]) {
          throw new AccountError(401, "The code expired or was already used. Make another code.");
        }
        codes.delete(key);
        const account = state.accounts[pairing.accountId];
        return { ...newSession(state, pairing.accountId, now()), ...(account?.profile ? { profile: account.profile } : {}) };
      });
    }
    if (path === "/v1/account/library" && method === "GET") {
      return store.run(false, state => {
        const { account } = authenticated(req, state, now());
        return { revision: account.revision, payload: account.library };
      });
    }
    if (path === "/v1/account/library" && method === "PUT") {
      take(req, "library.write", 30);
      await store.run(false, state => authenticated(req, state, now()));
      const body = await readJSON(req, librarySize + 1024);
      if (!Number.isSafeInteger(body.revision) || body.revision < 0 || !validLibrary(body.payload)) {
        throw new AccountError(400, "This library isn’t a supported backup.");
      }
      return store.run(true, state => {
        const { account } = authenticated(req, state, now());
        if (account.revision !== body.revision) throw new AccountError(409, "Another device synced first. Try again.");
        if (account.library !== body.payload) {
          account.revision += 1;
          account.library = body.payload;
        }
        return { revision: account.revision };
      });
    }
    if (path === "/v1/account" && method === "DELETE") {
      take(req, "account.delete", 10);
      return store.run(true, async state => {
        const { account, session } = authenticated(req, state, now());
        if (account.refreshToken && !provider) throw new AccountError(503, "Apple disconnection is temporarily unavailable.");
        if (account.refreshToken) await provider.revoke(account.refreshToken);
        delete state.accounts[session.accountId];
        for (const [key, value] of Object.entries(state.credentials ?? {})) {
          if (value.accountId === session.accountId) delete state.credentials[key];
        }
        for (const [key, value] of Object.entries(state.sessions)) {
          if (value.accountId === session.accountId) delete state.sessions[key];
        }
        for (const [key, value] of codes) if (value.accountId === session.accountId) codes.delete(key);
        state.tickets = state.tickets.filter(ticket => ticket.accountId !== session.accountId);
        return { ok: true };
      });
    }
    if (path === "/v1/support" && method === "POST") {
      take(req, "support", 12, 5 * minute);
      const body = await readJSON(req);
      const categories = ["question", "app", "feedback"];
      const message = typeof body.message === "string" ? body.message.trim() : "";
      if (!categories.includes(body.category) || message.length < 3 || message.length > 2000) {
        throw new AccountError(400, "Choose a category and enter up to 2,000 characters.");
      }
      const ticketId = randomBytes(8).toString("hex");
      const diagnostics = technicalDetails(body.diagnostics);
      return store.run(true, state => {
        let accountId;
        if (req.headers.authorization) {
          try { accountId = authenticated(req, state, now()).session.accountId; }
          catch { accountId = undefined; }
        }
        state.tickets = state.tickets.filter(ticket => ticket.created > now() - 90 * 24 * 60 * minute);
        if (state.tickets.length >= 1500) throw new AccountError(503, "The support inbox is temporarily full.");
        state.tickets.push({ ticketId, accountId, category: body.category, message, diagnostics, created: now() });
        return { ticketId };
      });
    }
    throw new AccountError(404, "Unknown account route.");
  }

  return async (req, res) => {
    if (!apiRoutes.has(req.url)) return false;
    try { json(res, 200, await dispatch(req)); }
    catch (error) {
      if (error instanceof AccountError) json(res, error.status, { error: error.message });
      else json(res, 503, { error: "The shared account service is temporarily unavailable." });
    }
    return true;
  };
}

/** Run by the deployment operator against the encrypted volume, never exposed as an HTTP route. */
export async function readSupportInbox({ storagePath, storageKey, now = Date.now }) {
  const key = Buffer.from(storageKey ?? "", "base64");
  if (!storagePath || key.length !== 32) throw new Error("The account storage location and key are required.");
  return new AccountStore(storagePath, key).run(false,
    state => state.tickets.filter(ticket => ticket.created > now() - 90 * 24 * 60 * minute));
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href && process.argv[2] === "support-inbox") {
  const inbox = await readSupportInbox({ storagePath: process.env.STUDY_ACCOUNT_STORAGE_PATH,
    storageKey: process.env.STUDY_ACCOUNT_STORAGE_KEY });
  process.stdout.write(JSON.stringify(inbox, null, 2) + "\n");
}
