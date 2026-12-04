import assert from "node:assert/strict";
import { generateKeyPairSync, randomBytes, sign } from "node:crypto";
import { once } from "node:events";
import { mkdtemp, readFile, rm } from "node:fs/promises";
import http from "node:http";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { createAccountHandler, readSupportInbox } from "./account.mjs";

const clientId = "app.stethoscore.test";
const rsa = generateKeyPairSync("rsa", { modulusLength: 2048 });
const ec = generateKeyPairSync("ec", { namedCurve: "prime256v1" });
const key = { ...rsa.publicKey.export({ format: "jwk" }), alg: "RS256", kid: "apple-fixture" };

const segment = value => Buffer.from(JSON.stringify(value)).toString("base64url");
function token(now, subject, claims = {}) {
  const stamp = Math.floor(now / 1000);
  const header = segment({ alg: "RS256", kid: key.kid });
  const value = segment({ iss: "https://appleid.apple.com", aud: clientId, sub: subject, iat: stamp, exp: stamp + 300, ...claims });
  const unsigned = header + "." + value;
  return unsigned + "." + sign("RSA-SHA256", Buffer.from(unsigned), rsa.privateKey).toString("base64url");
}

async function serve(handler) {
  const server = http.createServer(async (req, res) => {
    if (!await handler(req, res)) res.writeHead(404).end();
  });
  server.listen(0, "127.0.0.1");
  await once(server, "listening");
  return {
    stop: () => new Promise(resolve => { server.close(resolve); server.closeAllConnections(); }),
    async call(path, method = "GET", body, session) {
      const headers = {};
      if (body !== undefined) headers["content-type"] = "application/json";
      if (session) headers.authorization = "Bearer " + session.token;
      const response = await fetch("http://127.0.0.1:" + server.address().port + path,
        { method, headers, body: body === undefined ? undefined : JSON.stringify(body) });
      return { status: response.status, body: response.status === 404 && !response.headers.get("content-type")
        ? undefined : await response.json() };
    }
  };
}

test("account sessions, single-use pairing, sync revisions and deletion use encrypted persistence", async t => {
  const directory = await mkdtemp(join(tmpdir(), "stetho-account-test-"));
  t.after(() => rm(directory, { recursive: true, force: true }));
  let timestamp = Date.now();
  const revoked = [];
  const options = {
    storagePath: join(directory, "account.db"),
    storageKey: randomBytes(32).toString("base64"),
    now: () => timestamp,
    apple: { clientId, keyId: "signing-key", teamId: "team", privateKey: ec.privateKey.export({ type: "pkcs8", format: "pem" }) },
    fetch: async (url, request) => {
      if (url.endsWith("/keys")) return Response.json({ keys: [key] });
      const details = Object.fromEntries(request.body);
      assert.equal(details.client_id, clientId);
      assert.match(details.client_secret, /^[a-zA-Z0-9_.-]+$/);
      if (url.endsWith("/token")) {
        assert.equal(details.grant_type, "authorization_code");
        assert.match(details.code, /^user-/);
        return Response.json({ id_token: token(timestamp, details.code), refresh_token: "refresh-" + details.code });
      }
      assert.ok(url.endsWith("/revoke"));
      revoked.push(details.token);
      return new Response(null, { status: 200 });
    }
  };
  let server = await serve(createAccountHandler(options));
  t.after(() => server.stop());
  const call = (...args) => server.call(...args);
  assert.deepEqual((await call("/v1/account/config")).body, {
    signInWithApple: true, passwordAuth: true, pairing: true, support: true
  });
  assert.equal((await call("/v1/account")).status, 401);

  const signIn = async subject => {
    const challenge = (await call("/v1/account/apple/challenge", "POST", {})).body;
    const payload = { challengeId: challenge.id, authorizationCode: subject,
      identityToken: token(timestamp, subject, { nonce: challenge.nonce }) };
    const authenticated = await call("/v1/account/apple", "POST", payload);
    assert.equal(authenticated.status, 200);
    assert.equal((await call("/v1/account/apple", "POST", payload)).status, 401);
    return authenticated.body;
  };
  const challenge = (await call("/v1/account/apple/challenge", "POST", {})).body;
  assert.equal((await call("/v1/account/apple", "POST", {
    challengeId: challenge.id, authorizationCode: "user-incorrect", identityToken: token(timestamp, "user-incorrect", { nonce: "unrelated" })
  })).status, 401);

  const main = await signIn("user-first");
  const other = await signIn("user-other");
  const pairing = (await call("/v1/account/pair", "POST", {}, main)).body;
  assert.equal(pairing.code.length, 12);
  const pairResult = await call("/v1/account/pair/redeem", "POST", { code: pairing.code.toLowerCase().replace(/(.{4})/g, "$1-") });
  assert.equal(pairResult.status, 200);
  const second = pairResult.body;
  assert.equal(second.accountId, main.accountId);
  assert.notEqual(second.token, main.token);
  assert.equal((await call("/v1/account/pair/redeem", "POST", { code: pairing.code })).status, 401);

  const expired = (await call("/v1/account/pair", "POST", {}, main)).body.code;
  timestamp += 300_001;
  assert.equal((await call("/v1/account/pair/redeem", "POST", { code: expired })).status, 401);

  const payload = Buffer.from(JSON.stringify({ version: 1, folders: [], questions: [{ title: "private sample" }], materials: [], activity: {} })).toString("base64");
  assert.deepEqual((await call("/v1/account/library", "PUT", { revision: 0, payload }, main)).body, { revision: 1 });
  assert.deepEqual((await call("/v1/account/library", "GET", undefined, second)).body, { revision: 1, payload });
  assert.deepEqual((await call("/v1/account/library", "GET", undefined, other)).body, { revision: 0, payload: null });
  assert.equal((await call("/v1/account/library", "PUT", { revision: 0, payload }, second)).status, 409);

  const report = { category: "app", message: "Sample technical issue", diagnostics: {
    appVersion: "1.2", systemVersion: "27.2.0", crashCount: 2, hangCount: 1, rawLog: "discard this"
  } };
  const ticket = await call("/v1/support", "POST", report, second);
  assert.equal(ticket.status, 200);
  const inbox = await readSupportInbox(options);
  assert.equal(inbox[0].ticketId, ticket.body.ticketId);
  assert.deepEqual(inbox[0].diagnostics, { appVersion: "1.2", systemVersion: "27.2.0", crashCount: 2, hangCount: 1 });
  const persisted = await readFile(options.storagePath);
  assert.equal(persisted.includes(main.token), false);
  assert.equal(persisted.includes(report.message), false);
  assert.equal(persisted.includes(payload), false);

  await server.stop();
  server = await serve(createAccountHandler(options));
  assert.deepEqual((await call("/v1/account/library", "GET", undefined, second)).body, { revision: 1, payload });
  assert.equal((await call("/v1/account", "DELETE", undefined, main)).status, 200);
  for (const device of [main, second]) assert.equal((await call("/v1/account", "GET", undefined, device)).status, 401);
  assert.equal((await call("/v1/account", "GET", undefined, other)).status, 200);
  assert.deepEqual(revoked, ["refresh-user-first"]);
  assert.deepEqual(await readSupportInbox(options), []);
});

test("email and password registration and sign-in hash secrets and support cross-device sync", async t => {
  const directory = await mkdtemp(join(tmpdir(), "stetho-password-test-"));
  t.after(() => rm(directory, { recursive: true, force: true }));
  const options = {
    storagePath: join(directory, "account.db"),
    storageKey: randomBytes(32).toString("base64")
  };
  const server = await serve(createAccountHandler(options));
  t.after(() => server.stop());

  assert.equal((await server.call("/v1/account/register", "POST", { email: "bad", password: "short" })).status, 400);
  const secretPass = "Clinical-Recall-9281!";
  const registered = await server.call("/v1/account/register", "POST", {
    email: "  Student.Doctor@Med.Edu ",
    password: secretPass,
    displayName: "Maya Lin",
    studyStage: "Clinical clerkship"
  });
  assert.equal(registered.status, 200);
  assert.equal(registered.body.profile.email, "student.doctor@med.edu");
  assert.equal(registered.body.profile.displayName, "Maya Lin");

  assert.equal((await server.call("/v1/account/register", "POST", {
    email: "student.doctor@med.edu", password: secretPass
  })).status, 409);
  assert.equal((await server.call("/v1/account/login", "POST", {
    email: "student.doctor@med.edu", password: "Wrong-Password-1234"
  })).status, 401);
  assert.equal((await server.call("/v1/account/login", "POST", {
    email: "missing.doctor@med.edu", password: secretPass
  })).status, 401);

  const loggedIn = await server.call("/v1/account/login", "POST", {
    email: "STUDENT.DOCTOR@MED.EDU", password: secretPass
  });
  assert.equal(loggedIn.status, 200);
  assert.equal(loggedIn.body.accountId, registered.body.accountId);
  assert.equal(loggedIn.body.profile.studyStage, "Clinical clerkship");

  const stored = await readFile(options.storagePath);
  assert.equal(stored.includes(secretPass), false);
  assert.equal(stored.includes("student.doctor@med.edu"), false);

  assert.equal((await server.call("/v1/account", "DELETE", undefined, loggedIn.body)).status, 200);
  assert.equal((await server.call("/v1/account/login", "POST", {
    email: "student.doctor@med.edu", password: secretPass
  })).status, 401);
});

test("disabled account capabilities leave unrelated routes untouched", async t => {
  const server = await serve(createAccountHandler());
  t.after(() => server.stop());
  assert.deepEqual((await server.call("/v1/account/config")).body, {
    signInWithApple: false, passwordAuth: false, pairing: false, support: false
  });
  assert.equal((await server.call("/v1/account")).status, 503);
  assert.equal((await server.call("/v1/study", "POST", {})).status, 404);
});
