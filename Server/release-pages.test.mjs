import assert from "node:assert/strict";
import { once } from "node:events";
import test from "node:test";
import { createStudyServer } from "./server.mjs";

test("public App Store links work with no account or AI credentials", async t => {
  const server = createStudyServer({ supportEmail: "help@example.org" });
  t.after(() => server.close());
  server.listen(0, "127.0.0.1");
  await once(server, "listening");
  const base = `http://127.0.0.1:${server.address().port}`;
  const privacy = await fetch(base + "/privacy");
  assert.equal(privacy.status, 200);
  assert.match(privacy.headers.get("content-type"), /^text\/html/);
  assert.match(await privacy.text(), /Anthropic[\s\S]+mailto:help@example\.org/);

  const support = await fetch(base + "/support");
  assert.equal(support.status, 200);
  assert.match(await support.text(), /Delete account|delete your account/);
  assert.equal((await fetch(base + "/support", { method: "HEAD" })).status, 200);
  assert.equal((await fetch(base + "/support", { method: "POST" })).status, 404);
});

test("invalid public contact configuration fails on startup", () => {
  assert.throws(() => createStudyServer({ supportEmail: 'help@example.org"><script' }), /STUDY_SUPPORT_EMAIL/);
});
