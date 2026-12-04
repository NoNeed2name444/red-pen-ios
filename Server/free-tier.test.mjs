import assert from "node:assert/strict";
import test from "node:test";
import { randomUUID } from "node:crypto";
import { createStudyServer } from "./server.mjs";
import { DEFAULT_FREE_MODELS } from "./free-providers.mjs";
import { providerFixture } from "../ci/study-test-server.mjs";

const freeConfig = {
  geminiApiKey: "gem-test-key",
  geminiModels: ["gemini-4-hydrogen", "gemini-3.8-flash"],
  cloudflareAccountId: "cf-acct-123",
  cloudflareApiToken: "cf-token-456",
  cloudflareModels: ["@cf/nvidia/nemotron-3-120b-a12b", "@cf/mistralai/mistral-small-3.1-24b-instruct"]
};

const sampleMCQs = {
  title: "Pulmonary circulation",
  questions: [
    {
      stem: "Which chamber pumps into the pulmonary trunk?",
      options: ["Right ventricle", "Left atrium", "Left ventricle", "Right atrium"],
      key: 0,
      explanation: "Blood leaves the right ventricle through the pulmonary valve into the pulmonary trunk."
    },
    {
      stem: "Which tissue attaches a muscle to a bone?",
      options: ["Ligament", "Articular cartilage", "Tendon", "Periosteum"],
      key: 2,
      explanation: "A tendon transfers muscle force to bone."
    },
    {
      stem: "Which cranial nerve transmits visual signals?",
      options: ["Oculomotor", "Optic", "Trochlear", "Abducens"],
      key: 1,
      explanation: "The optic nerve is formed from retinal ganglion cell axons."
    }
  ]
};

function freeResponseFor(schemaProps, rawInput) {
  if (schemaProps?.items) {
    const parsed = JSON.parse(rawInput);
    if (parsed.questions) {
      return {
        items: parsed.questions.map(q => {
          const target = /nerve/i.test(q.stem) ? "optic" : /chamber/i.test(q.stem) ? "right ventricle" : "tendon";
          return {
            i: q.i,
            choice: q.options.findIndex(opt => opt.trim().toLowerCase() === target),
            reason: "Independent cross-family solve."
          };
        })
      };
    }
    return {
      items: parsed.items.map(item => ({ i: item.i, risk: 1, issues: [], evidence: "none", citations: [], highStakes: false }))
    };
  }
  if (schemaProps?.questions) return sampleMCQs;
  if (schemaProps?.cards) {
    return {
      title: "Anatomy cards",
      cards: [
        { kind: "occlusion", front: "Which nerve is masked?", back: "Optic nerve", why: "Carries visual signals.",
          imageIndex: 0, region: { x: 100, y: 120, w: 220, h: 90 } }
      ]
    };
  }
  return {
    explanation: "The right ventricle ejects blood through the pulmonary valve into the pulmonary trunk.",
    recallQuestion: "Which valve separates the right ventricle from the pulmonary trunk?",
    recallAnswer: "The pulmonary valve."
  };
}

function makeFreeFixture({ failGeminiStatus = null, onCall = () => {} } = {}) {
  const calls = [];
  const send = async (url, request) => {
    if (url.startsWith("https://api.anthropic.com/")) {
      calls.push({ provider: "anthropic", url, model: JSON.parse(request.body).model });
      onCall(calls[calls.length - 1]);
      return providerFixture(url, request);
    }
    if (url.startsWith("https://generativelanguage.googleapis.com/")) {
      const model = decodeURIComponent(url.match(/\/models\/([^:]+):generateContent/)?.[1] ?? "");
      assert.equal(request.headers["x-goog-api-key"], freeConfig.geminiApiKey);
      const body = JSON.parse(request.body);
      const entry = { provider: "gemini", url, model, body };
      calls.push(entry);
      onCall(entry);
      if (failGeminiStatus && (typeof failGeminiStatus === "number" || failGeminiStatus(model))) {
        const status = typeof failGeminiStatus === "number" ? failGeminiStatus : failGeminiStatus(model);
        if (status) return Response.json({ error: { message: "rate limited" } }, { status });
      }
      const userText = body.contents[0].parts.filter(p => p.text).map(p => p.text).join("\n");
      const result = freeResponseFor(body.generationConfig?.responseJsonSchema?.properties, userText);
      return Response.json({
        modelVersion: model,
        candidates: [{ finishReason: "STOP", content: { parts: [{ text: JSON.stringify(result) }] } }]
      });
    }
    if (url.startsWith("https://api.cloudflare.com/client/v4/accounts/")) {
      const model = url.match(/\/ai\/run\/(.+)$/)?.[1] ?? "";
      assert.equal(request.headers.authorization, `Bearer ${freeConfig.cloudflareApiToken}`);
      const body = JSON.parse(request.body);
      const entry = { provider: "workers-ai", url, model, body };
      calls.push(entry);
      onCall(entry);
      const schemaProps = body.response_format?.json_schema?.properties;
      const result = freeResponseFor(schemaProps, body.messages[1].content);
      return Response.json({ success: true, result: { response: result } });
    }
    assert.fail(`Unexpected provider URL: ${url}`);
  };
  return { calls, send };
}

test("health reports configured free-tier providers (Gemini and Cloudflare Workers AI only)", async t => {
  const server = createStudyServer({ apiKey: "sk-ant-test", freeProviders: freeConfig, send: providerFixture });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());
  const health = await fetch(`http://127.0.0.1:${server.address().port}/health`).then(r => r.json());
  assert.equal(health.configured, true);
  assert.deepEqual(health.freeTier, {
    configured: true,
    providers: ["gemini", "workers-ai"],
    models: [
      "gemini-4-hydrogen",
      "gemini-3.8-flash",
      "@cf/nvidia/nemotron-3-120b-a12b",
      "@cf/mistralai/mistral-small-3.1-24b-instruct"
    ]
  });
  assert.ok(DEFAULT_FREE_MODELS.gemini.length > 0 && DEFAULT_FREE_MODELS.workersAI.length > 0);
});

test("free tier generates with Gemini and performs cross-family review with Cloudflare Workers AI", async t => {
  const fixture = makeFreeFixture();
  const server = createStudyServer({ freeProviders: freeConfig, send: fixture.send });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());

  const response = await fetch(`http://127.0.0.1:${server.address().port}/v1/study`, {
    method: "POST",
    headers: { "content-type": "application/json", "x-study-tier": "free" },
    body: JSON.stringify({
      task: "generate",
      mode: "mcq",
      input: "The right ventricle pumps blood into the pulmonary trunk."
    })
  });
  assert.equal(response.status, 200);
  const payload = await response.json();
  assert.equal(payload.tier, "free");
  assert.equal(payload.model, "gemini-4-hydrogen");
  assert.equal(payload.reviewModel, "@cf/nvidia/nemotron-3-120b-a12b");
  assert.equal(payload.draft.questions.length, 3);
  assert.equal(payload.held.length, 0);

  // Stage 1: Gemini generated; Stage 2: Cloudflare Workers AI (different family) reviewed + blind-solved
  assert.equal(fixture.calls[0].provider, "gemini");
  assert.equal(fixture.calls[0].model, "gemini-4-hydrogen");
  assert.deepEqual(fixture.calls.slice(1).map(c => c.provider), ["workers-ai", "workers-ai"]);
  assert.deepEqual(fixture.calls.slice(1).map(c => c.model), [
    "@cf/nvidia/nemotron-3-120b-a12b",
    "@cf/nvidia/nemotron-3-120b-a12b"
  ]);
  // Cross-family independence: Google writer reviewed by NVIDIA model family!
  assert.ok(payload.verification.every(report =>
    report.modelReview.provider === "@cf/nvidia/nemotron-3-120b-a12b" &&
    report.modelReview.writerFamilyExcluded === false &&
    report.modelReview.independentFamilies === 1
  ));
});

test("free tier falls back from rate-limited Gemini to Cloudflare Workers AI automatically", async t => {
  const fixture = makeFreeFixture({ failGeminiStatus: 429 });
  const server = createStudyServer({ freeProviders: freeConfig, send: fixture.send });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());

  const response = await fetch(`http://127.0.0.1:${server.address().port}/v1/study`, {
    method: "POST",
    headers: { "content-type": "application/json", "x-study-tier": "free" },
    body: JSON.stringify({ task: "ask", input: "Which chamber pumps blood into the pulmonary trunk?" })
  });
  assert.equal(response.status, 200);
  const payload = await response.json();
  assert.equal(payload.tier, "free");
  assert.equal(payload.model, "@cf/nvidia/nemotron-3-120b-a12b");
  // Tried both Gemini models, then fell back to Workers AI
  assert.deepEqual(fixture.calls.map(c => c.model), [
    "gemini-4-hydrogen",
    "gemini-3.8-flash",
    "@cf/nvidia/nemotron-3-120b-a12b"
  ]);
});

test("free tier routes multimodal image requests to Gemini and rejects text-only Workers AI", async t => {
  const fixture = makeFreeFixture();
  const visionServer = createStudyServer({ freeProviders: freeConfig, send: fixture.send, verifyGenerated: false });
  await new Promise(resolve => visionServer.listen(0, "127.0.0.1", resolve));
  t.after(() => visionServer.close());

  const okRes = await fetch(`http://127.0.0.1:${visionServer.address().port}/v1/study`, {
    method: "POST",
    headers: { "content-type": "application/json", "x-study-tier": "free" },
    body: JSON.stringify({
      task: "generate",
      mode: "anki",
      cardFormat: "occlusion",
      input: "",
      images: ["/9j/AA=="]
    })
  });
  assert.equal(okRes.status, 200);
  assert.equal(fixture.calls[0].provider, "gemini");
  assert.ok(fixture.calls[0].body.contents[0].parts.some(part => part.inline_data?.mime_type === "image/jpeg"));

  const workersOnly = createStudyServer({
    freeProviders: {
      cloudflareAccountId: freeConfig.cloudflareAccountId,
      cloudflareApiToken: freeConfig.cloudflareApiToken
    },
    send: fixture.send
  });
  await new Promise(resolve => workersOnly.listen(0, "127.0.0.1", resolve));
  t.after(() => workersOnly.close());

  const noVision = await fetch(`http://127.0.0.1:${workersOnly.address().port}/v1/study`, {
    method: "POST",
    headers: { "content-type": "application/json", "x-study-tier": "free" },
    body: JSON.stringify({
      task: "generate",
      mode: "anki",
      cardFormat: "occlusion",
      input: "",
      images: ["/9j/AA=="]
    })
  });
  assert.equal(noVision.status, 503);
});

test("pro token gating routes unauthenticated callers to free tier and keeps paid and free budgets separate", async t => {
  const fixture = makeFreeFixture();
  const server = createStudyServer({
    apiKey: "sk-ant-paid",
    freeProviders: freeConfig,
    proAccessTokens: "pro-secret-token",
    dailyLimit: 2,
    freeDailyLimit: 1,
    send: fixture.send
  });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());
  const url = `http://127.0.0.1:${server.address().port}/v1/study`;

  // Unauthenticated default request automatically uses free tier
  const freeRes = await fetch(url, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ task: "ask", input: "Pulmonary trunk" })
  });
  assert.equal(freeRes.status, 200);
  const freeData = await freeRes.json();
  assert.equal(freeData.tier, "free");
  assert.equal(freeData.model, "gemini-4-hydrogen");

  // Second free request hits freeDailyLimit=1
  const freeLimited = await fetch(url, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ task: "ask", input: "Pulmonary trunk" })
  });
  assert.equal(freeLimited.status, 429);

  // Explicit paid request without Pro token is rejected with 402
  const rejectedPaid = await fetch(url, {
    method: "POST",
    headers: { "content-type": "application/json", "x-study-tier": "paid" },
    body: JSON.stringify({ task: "ask", input: "Pulmonary trunk" })
  });
  assert.equal(rejectedPaid.status, 402);

  // Valid Pro token uses paid Haiku 5.5 lane, unaffected by exhausted free quota
  const proRes = await fetch(url, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      "x-study-tier": "paid",
      "x-study-pro-token": "pro-secret-token"
    },
    body: JSON.stringify({ task: "ask", input: "Pulmonary trunk" })
  });
  assert.equal(proRes.status, 200);
  const proData = await proRes.json();
  assert.equal(proData.tier, "paid");
  assert.equal(proData.model, "claude-haiku-5-5");
});

test("durable background generation jobs support the free tier", async t => {
  const fixture = makeFreeFixture();
  const server = createStudyServer({ freeProviders: freeConfig, send: fixture.send });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());
  const base = `http://127.0.0.1:${server.address().port}`;
  const path = `${base}/v1/generation-jobs/${randomUUID()}`;
  const auth = `Bearer ${randomUUID()}${randomUUID()}`;

  const put = await fetch(path, {
    method: "PUT",
    headers: { "content-type": "application/json", authorization: auth, "x-study-tier": "free" },
    body: JSON.stringify({ task: "generate", mode: "mcq", input: "Right ventricle pumps blood into the pulmonary trunk." })
  });
  assert.equal(put.status, 202);

  let state;
  for (let i = 0; i < 100; i++) {
    state = await fetch(path, { headers: { authorization: auth } }).then(r => r.json());
    if (state.state === "ready" || state.state === "failed") break;
    await new Promise(resolve => setTimeout(resolve, 15));
  }
  assert.equal(state.state, "ready");
  assert.equal(state.result.tier, "free");
  assert.equal(state.result.model, "gemini-4-hydrogen");
  assert.equal(state.result.reviewModel, "@cf/nvidia/nemotron-3-120b-a12b");
});

test("free tier supports Firebase AI Logic Gemini with optional App Check and Workers AI review", async t => {
  const calls = [];
  const send = async (url, request) => {
    if (url.startsWith("https://firebaseappcheck.googleapis.com/")) {
      calls.push({ kind: "appcheck", url });
      assert.equal(request.headers["x-goog-api-key"], "fb-api-key");
      return Response.json({ token: "appcheck-jwt-token", ttl: "3600s" });
    }
    if (url.startsWith("https://firebasevertexai.googleapis.com/v1beta/projects/stetho-proj/models/")) {
      const model = decodeURIComponent(url.match(/\/models\/([^:]+):generateContent/)?.[1] ?? "");
      calls.push({ kind: "firebase", model });
      assert.equal(request.headers["x-goog-api-key"], "fb-api-key");
      assert.equal(request.headers["x-firebase-appcheck"], "appcheck-jwt-token");
      const body = JSON.parse(request.body);
      const userText = body.contents[0].parts.map(p => p.text).join("\n");
      const result = freeResponseFor(body.generationConfig?.responseJsonSchema?.properties, userText);
      return Response.json({
        modelVersion: model,
        candidates: [{ finishReason: "STOP", content: { parts: [{ text: JSON.stringify(result) }] } }]
      });
    }
    if (url.startsWith("https://api.cloudflare.com/client/v4/accounts/cf-acct-123/ai/run/")) {
      const model = url.match(/\/ai\/run\/(.+)$/)?.[1] ?? "";
      calls.push({ kind: "workers-ai", model });
      const body = JSON.parse(request.body);
      const result = freeResponseFor(body.response_format?.json_schema?.properties, body.messages[1].content);
      return Response.json({ success: true, result: { response: result } });
    }
    assert.fail(`Unexpected URL: ${url}`);
  };
  const server = createStudyServer({
    freeProviders: {
      firebaseApiKey: "fb-api-key",
      firebaseProjectId: "stetho-proj",
      firebaseAppId: "1:123456:ios:abcdef",
      appCheckDebugToken: "debug-tok",
      firebaseModels: ["gemini-3.5-flash"],
      cloudflareAccountId: "cf-acct-123",
      cloudflareApiToken: "cf-token-456",
      cloudflareModels: ["@cf/nvidia/nemotron-3-120b-a12b"]
    },
    send
  });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());

  const res = await fetch(`http://127.0.0.1:${server.address().port}/v1/study`, {
    method: "POST",
    headers: { "content-type": "application/json", "x-study-tier": "free" },
    body: JSON.stringify({
      task: "generate",
      mode: "mcq",
      input: "The right ventricle pumps blood into the pulmonary trunk."
    })
  });
  assert.equal(res.status, 200);
  const payload = await res.json();
  assert.equal(payload.tier, "free");
  assert.equal(payload.model, "gemini-3.5-flash");
  assert.equal(payload.reviewModel, "@cf/nvidia/nemotron-3-120b-a12b");
  assert.equal(calls[0].kind, "appcheck");
  assert.equal(calls[1].kind, "firebase");
  assert.deepEqual(calls.slice(2).map(c => c.kind), ["workers-ai", "workers-ai"]);
});
