import assert from "node:assert/strict";
import test from "node:test";
import { randomUUID } from "node:crypto";
import { createStudyServer } from "./server.mjs";
import { DEFAULT_FREE_MODELS, freeConfigFromEnv, localCompletionsUrl } from "./free-providers.mjs";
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

function makeQuestions(count, prefix = "Q") {
  return {
    title: "MedGemma instant quiz",
    questions: Array.from({ length: count }, (_, idx) => ({
      stem: `${prefix}-${idx + 1}: Which structure carries deoxygenated blood from the right ventricle?`,
      options: ["Pulmonary trunk", "Aorta", "Pulmonary vein", "Coronary sinus"],
      key: 0,
      explanation: "Blood exits the right ventricle through the pulmonary valve into the pulmonary trunk."
    }))
  };
}

function makeCards(count, prefix = "Card") {
  return {
    title: "MedGemma instant deck",
    cards: Array.from({ length: count }, (_, idx) => ({
      front: `${prefix}-${idx + 1}: Which valve guards the right ventricular outflow?`,
      back: "Pulmonary valve",
      why: "Prevents backflow from the pulmonary trunk."
    }))
  };
}

function makeCases(count, prefix = "Case") {
  return {
    title: "MedGemma instant cases",
    patients: Array.from({ length: count }, (_, idx) => ({
      title: `${prefix}-${idx + 1}: Postural dizziness`,
      presentation: "Presents with light-headedness on standing after fluid loss.",
      observations: "BP 98/64 mmHg, HR 104 bpm, SpO2 99%.",
      budget: 15,
      differential: ["Volume depletion", "Vestibular neuritis"],
      correctDiagnosis: 0,
      nextSteps: ["Oral/IV rehydration", "Vestibular rehabilitation"],
      correctStep: 0,
      teaching: "Orthostatic hypotension after fluid loss reflects volume depletion.",
      actions: [
        { title: "Fluid intake history", result: "Minimal oral intake for 24h.", minutes: 2, key: true, redFlag: false, mustNotMiss: false, lowYield: false },
        { title: "Screen for GI bleeding", result: "No melena or hematemesis.", minutes: 2, key: false, redFlag: true, mustNotMiss: true, lowYield: false },
        { title: "Orthostatic vitals", result: "Systolic BP drops 24 mmHg on standing.", minutes: 3, key: true, redFlag: false, mustNotMiss: false, lowYield: false }
      ]
    }))
  };
}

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
    if (url.startsWith("https://generativelanguage.googleapis.com/") && request.headers["x-stethoscore-role"]) {
      const model = decodeURIComponent(url.match(/\/models\/([^:]+):generateContent/)?.[1] ?? "");
      calls.push({ provider: "paid-gemini", url, model });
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

test("health reports configured free-tier providers and 40/40/10 limits", async t => {
  const server = createStudyServer({ apiKey: "gem-paid-test", freeProviders: freeConfig, send: providerFixture });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());
  const health = await fetch(`http://127.0.0.1:${server.address().port}/health`).then(r => r.json());
  assert.equal(health.configured, true);
  assert.deepEqual(health.freeTier, {
    configured: true,
    instant: true,
    providers: ["gemini", "workers-ai"],
    models: [
      "gemini-4-hydrogen",
      "gemini-3.8-flash",
      "@cf/nvidia/nemotron-3-120b-a12b",
      "@cf/mistralai/mistral-small-3.1-24b-instruct"
    ],
    limits: { questions: 40, cards: 40, cases: 10 }
  });
  assert.ok(DEFAULT_FREE_MODELS.local.includes("medgemma2"));
});

test("free tier uses local MedGemma 2 instantly (single call) and strictly enforces 40 questions, 40 cards, and 10 cases", async t => {
  let callCounter = 0;
  const calls = [];
  const send = async (url, request) => {
    assert.equal(url, "http://127.0.0.1:11434/v1/chat/completions");
    const body = JSON.parse(request.body);
    assert.equal(body.reasoning_effort, "none");
    callCounter++;
    calls.push({ model: body.model, system: body.messages[0].content });
    const schemaProps = body.response_format?.json_schema?.schema?.properties ?? {};
    let result;
    if (schemaProps.questions) {
      const m = body.messages[0].content.match(/Write exactly (\d+) items/);
      const count = m ? Number(m[1]) : 3;
      result = makeQuestions(count, `B${callCounter}`);
    } else if (schemaProps.cards) {
      const m = body.messages[0].content.match(/Write (\d+) high-yield/);
      const count = m ? Number(m[1]) : 5;
      result = makeCards(count, `C${callCounter}`);
    } else if (schemaProps.patients) {
      const m = body.messages[0].content.match(/Write (\d+) high-yield/);
      const count = m ? Number(m[1]) : 2;
      result = makeCases(count, `P${callCounter}`);
    } else {
      result = freeResponseFor(schemaProps, body.messages[1].content);
    }
    return Response.json({
      model: "medgemma2",
      choices: [{ finish_reason: "stop", message: { content: JSON.stringify(result) } }]
    });
  };

  const server = createStudyServer({
    freeProviders: { localBaseUrl: "http://127.0.0.1:11434", localModels: ["medgemma2"] },
    freeDailyLimit: 100,
    send
  });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());
  const url = `http://127.0.0.1:${server.address().port}/v1/study`;
  const post = body => fetch(url, {
    method: "POST",
    headers: { "content-type": "application/json", "x-study-tier": "free" },
    body: JSON.stringify(body)
  });

  // Instant single-pass generation on MedGemma 2: no orchestrator, no slow review call
  const instantMcq = await post({
    task: "generate", mode: "mcq", mcq: { count: 10, difficulty: "exam" },
    input: "Pulmonary valve separates the right ventricle from the pulmonary trunk."
  });
  assert.equal(instantMcq.status, 200);
  const mcqBody = await instantMcq.json();
  assert.equal(mcqBody.tier, "free");
  assert.equal(mcqBody.model, "medgemma2");
  assert.equal(mcqBody.orchestratorModel, undefined);
  assert.equal(mcqBody.reviewModel, null);
  assert.equal(mcqBody.draft.questions.length, 10);
  assert.equal(calls.length, 1, "Instant free tier should make exactly 1 MedGemma 2 call with no orchestrator/review delay");
  assert.deepEqual(mcqBody.freeQuota.questions, { used: 10, limit: 40 });

  // Requesting > 40 questions on free tier is rejected immediately (400)
  const over40Q = await post({
    task: "generate", mode: "mcq", mcq: { count: 41, difficulty: "exam" }, input: "Pulmonary trunk."
  });
  assert.equal(over40Q.status, 400);

  // Requesting 30 more brings daily questions to exactly 40/40 (instant batches of 10)
  const thirtyMore = await post({
    task: "generate", mode: "mcq", mcq: { count: 30, difficulty: "exam" }, input: "Pulmonary trunk."
  });
  assert.equal(thirtyMore.status, 200);
  const thirtyBody = await thirtyMore.json();
  assert.equal(thirtyBody.draft.questions.length, 30);
  assert.deepEqual(thirtyBody.freeQuota.questions, { used: 40, limit: 40 });

  // Any further question generation hits the 40-question free limit (429)
  const blockedQ = await post({
    task: "generate", mode: "mcq", mcq: { count: 1, difficulty: "exam" }, input: "Pulmonary trunk."
  });
  assert.equal(blockedQ.status, 429);

  // Cards: 41 rejected (400); 40 allowed; subsequent card generation blocked (429)
  const over40C = await post({ task: "generate", mode: "anki", count: 41, input: "Pulmonary trunk." });
  assert.equal(over40C.status, 400);
  const fortyCards = await post({ task: "generate", mode: "anki", count: 40, input: "Pulmonary trunk." });
  assert.equal(fortyCards.status, 200);
  const cardsBody = await fortyCards.json();
  assert.equal(cardsBody.draft.cards.length, 40);
  assert.deepEqual(cardsBody.freeQuota.cards, { used: 40, limit: 40 });
  const blockedCards = await post({ task: "generate", mode: "anki", count: 3, input: "Pulmonary trunk." });
  assert.equal(blockedCards.status, 429);

  // Cases: 11 rejected (400); 10 allowed; subsequent case generation blocked (429)
  const over10Cases = await post({ task: "generate", mode: "cases", count: 11, input: "Pulmonary trunk." });
  assert.equal(over10Cases.status, 400);
  const tenCases = await post({ task: "generate", mode: "cases", count: 10, input: "Pulmonary trunk." });
  assert.equal(tenCases.status, 200);
  const casesBody = await tenCases.json();
  assert.equal(casesBody.draft.patients.length, 10);
  assert.deepEqual(casesBody.freeQuota.cases, { used: 10, limit: 10 });
  const blockedCases = await post({ task: "generate", mode: "cases", count: 1, input: "Pulmonary trunk." });
  assert.equal(blockedCases.status, 429);
});

test("free tier supports optional cross-family review when freeInstantMode is off", async t => {
  const fixture = makeFreeFixture();
  const server = createStudyServer({ freeProviders: freeConfig, freeInstantMode: false, send: fixture.send });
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
  assert.equal(fixture.calls[0].provider, "gemini");
  assert.deepEqual(fixture.calls.slice(1).map(c => c.provider), ["workers-ai", "workers-ai"]);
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
    apiKey: "gem-paid-key",
    freeProviders: freeConfig,
    proAccessTokens: "pro-secret-token",
    dailyLimit: 5,
    freeDailyLimit: 1,
    send: fixture.send
  });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());
  const url = `http://127.0.0.1:${server.address().port}/v1/study`;

  const freeRes = await fetch(url, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ task: "ask", input: "Pulmonary trunk" })
  });
  assert.equal(freeRes.status, 200);
  const freeData = await freeRes.json();
  assert.equal(freeData.tier, "free");
  assert.equal(freeData.model, "gemini-4-hydrogen");

  const freeLimited = await fetch(url, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ task: "ask", input: "Pulmonary trunk" })
  });
  assert.equal(freeLimited.status, 429);

  const rejectedPaid = await fetch(url, {
    method: "POST",
    headers: { "content-type": "application/json", "x-study-tier": "paid" },
    body: JSON.stringify({ task: "ask", input: "Pulmonary trunk" })
  });
  assert.equal(rejectedPaid.status, 402);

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
  assert.equal(proData.model, "gemini-3.5-flash-lite");
});

test("durable background generation jobs support the instant free tier", async t => {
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
  assert.equal(state.result.reviewModel, null);
});

test("free tier supports Firebase AI Logic Gemini with optional App Check", async t => {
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
    assert.fail(`Unexpected URL: ${url}`);
  };
  const server = createStudyServer({
    freeProviders: {
      firebaseApiKey: "fb-api-key",
      firebaseProjectId: "stetho-proj",
      firebaseAppId: "1:123456:ios:abcdef",
      appCheckDebugToken: "debug-tok",
      firebaseModels: ["gemini-3.5-flash"]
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
  assert.equal(calls[0].kind, "appcheck");
  assert.equal(calls[1].kind, "firebase");
});

test("local MedGemma 2 connector normalizes URLs, parses env config, handles vision, format fallback, and down fallback", async t => {
  assert.equal(localCompletionsUrl("http://127.0.0.1:11434"), "http://127.0.0.1:11434/v1/chat/completions");
  assert.equal(localCompletionsUrl("http://127.0.0.1:11434/v1/"), "http://127.0.0.1:11434/v1/chat/completions");
  assert.equal(localCompletionsUrl("http://127.0.0.1:8000/v1/chat/completions"), "http://127.0.0.1:8000/v1/chat/completions");

  const envCfg = freeConfigFromEnv({
    LOCAL_LLM_BASE_URL: "http://127.0.0.1:11434",
    LOCAL_LLM_MODELS: "medgemma2,qwen3:8b",
    LOCAL_LLM_API_KEY: "local-secret",
    LOCAL_LLM_VISION: "false"
  });
  assert.equal(envCfg.localBaseUrl, "http://127.0.0.1:11434");
  assert.deepEqual(envCfg.localModels, ["medgemma2", "qwen3:8b"]);
  assert.equal(envCfg.localApiKey, "local-secret");
  assert.equal(envCfg.localVision, false);

  const seen = [];
  const send = async (url, request) => {
    const body = JSON.parse(request.body);
    seen.push({ url, model: body.model, format: body.response_format?.type ?? "none", content: body.messages[1].content });
    if (body.response_format?.type === "json_schema") {
      return Response.json({ error: "json_schema unsupported" }, { status: 400 });
    }
    const result = freeResponseFor({ cards: {} }, "");
    return Response.json({
      model: "google/medgemma-2-E4B-it",
      choices: [{ finish_reason: "stop", message: { content: `<thought>Checking labels.</thought>\n\`\`\`json\n${JSON.stringify(result)}\n\`\`\`` } }]
    });
  };

  const visionServer = createStudyServer({
    freeProviders: {
      localBaseUrl: "http://127.0.0.1:8000/v1",
      localModels: ["google/medgemma-2-E4B-it"]
    },
    send
  });
  await new Promise(resolve => visionServer.listen(0, "127.0.0.1", resolve));
  t.after(() => visionServer.close());

  const res = await fetch(`http://127.0.0.1:${visionServer.address().port}/v1/study`, {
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
  assert.equal(res.status, 200);
  const payload = await res.json();
  assert.equal(payload.model, "google/medgemma-2-E4B-it");
  assert.deepEqual(seen.map(s => s.format), ["json_schema", "json_object"]);
  assert.ok(Array.isArray(seen[1].content));
  assert.ok(seen[1].content.some(part => part.type === "image_url" && part.image_url?.url === "data:image/jpeg;base64,/9j/AA=="));

  const downLocal = createStudyServer({
    freeProviders: { localBaseUrl: "http://127.0.0.1:11434", localModels: ["medgemma2"] },
    send: async () => { throw new TypeError("fetch failed (ECONNREFUSED)"); }
  });
  await new Promise(resolve => downLocal.listen(0, "127.0.0.1", resolve));
  t.after(() => downLocal.close());

  const downRes = await fetch(`http://127.0.0.1:${downLocal.address().port}/v1/study`, {
    method: "POST",
    headers: { "content-type": "application/json", "x-study-tier": "free" },
    body: JSON.stringify({ task: "ask", input: "Pulmonary trunk" })
  });
  assert.equal(downRes.status, 503);
  assert.match((await downRes.json()).error, /LOCAL_LLM_BASE_URL/);

  const cloudFixture = makeFreeFixture();
  const hybridServer = createStudyServer({
    freeProviders: {
      localBaseUrl: "http://127.0.0.1:11434",
      localModels: ["medgemma2"],
      geminiApiKey: freeConfig.geminiApiKey,
      geminiModels: ["gemini-4-hydrogen"]
    },
    send: async (url, request) => {
      if (url.startsWith("http://127.0.0.1:11434")) {
        throw new TypeError("fetch failed (ECONNREFUSED)");
      }
      return cloudFixture.send(url, request);
    }
  });
  await new Promise(resolve => hybridServer.listen(0, "127.0.0.1", resolve));
  t.after(() => hybridServer.close());

  const hybridRes = await fetch(`http://127.0.0.1:${hybridServer.address().port}/v1/study`, {
    method: "POST",
    headers: { "content-type": "application/json", "x-study-tier": "free" },
    body: JSON.stringify({ task: "ask", input: "Pulmonary trunk" })
  });
  assert.equal(hybridRes.status, 200);
  assert.equal((await hybridRes.json()).model, "gemini-4-hydrogen");
});
