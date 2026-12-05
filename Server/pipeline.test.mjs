import assert from "node:assert/strict";
import test from "node:test";
import { createStudyServer } from "./server.mjs";
import {
  flashLiteGenerate,
  generationModel,
  neonOrchestrate,
  neonReview,
  orchestratorModel,
  reviewModel
} from "./providers.mjs";
import { modes } from "./generation.mjs";
import { extractGeminiRequest, geminiJsonResponse, providerFixture } from "../ci/study-test-server.mjs";

function recordPipeline(override) {
  const calls = [];
  const send = async (url, request) => {
    const parsed = extractGeminiRequest(url, request);
    const { model, fields, text, role: headerRole, body } = parsed;
    const role = headerRole || (fields.items
      ? (JSON.parse(text).questions ? "blind-solve" : "reviewer")
      : (fields.concepts || fields.targets || fields.cases || fields.stations?.items?.properties?.focus ? "orchestrator" : "worker"));
    const effectiveRole = fields.items && JSON.parse(text).questions ? "blind-solve" : role;
    calls.push({
      url,
      apiKey: request.headers["x-goog-api-key"],
      model,
      role: effectiveRole,
      thinkingLevel: body.generationConfig?.thinkingConfig?.thinkingLevel ?? null
    });
    if (override) {
      const custom = await override({ url, request, ...parsed, role: effectiveRole, calls });
      if (custom) return custom;
    }
    return providerFixture(url, request);
  };
  return { calls, send };
}

test("health reports Gemini 4 Neon orchestrator/reviewer, Gemini 3.5 Flash-Lite workers, and free-tier 40/40/10 limits", async t => {
  const server = createStudyServer({ apiKey: "gem-paid-test-key", send: providerFixture });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());
  const response = await fetch(`http://127.0.0.1:${server.address().port}/health`);
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), {
    model: "gemini-3.5-flash-lite",
    generationModel: "gemini-3.5-flash-lite",
    orchestratorModel: "gemini-4-neon",
    reviewModel: "gemini-4-neon",
    parallelWorkers: 12,
    configured: true,
    freeTier: {
      configured: false,
      instant: true,
      providers: [],
      models: [],
      limits: { questions: 40, cards: 40, cases: 10 }
    }
  });
});

test("paid study pipeline runs Neon orchestrator -> parallel Gemini 3.5 Flash-Lite workers -> Neon reviewer across modes", async t => {
  const recorder = recordPipeline();
  const server = createStudyServer({ apiKey: "gem-paid-test", dailyLimit: 80, send: recorder.send });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());
  const post = (route, body) => fetch(`http://127.0.0.1:${server.address().port}${route}`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify(body)
  });

  for (const mode of modes) {
    recorder.calls.length = 0;
    const response = await post("/v1/study", {
      task: "generate",
      mode,
      input: "The right ventricle pumps deoxygenated blood through the pulmonary valve into the pulmonary trunk."
    });
    assert.equal(response.status, 200);
    const payload = await response.json();
    assert.equal(payload.model, generationModel);
    assert.equal(payload.reviewModel, reviewModel);
    assert.ok(payload.verification.length > 0);
    assert.ok(payload.verification.every(report => report.modelReview.provider === "gemini-4-neon"));

    const orchestrated = ["mcq", "anki", "cases", "osce"].includes(mode);
    if (orchestrated) {
      assert.equal(payload.orchestratorModel, orchestratorModel);
      assert.equal(recorder.calls[0].role, "orchestrator");
      assert.equal(recorder.calls[0].model, "gemini-4-neon");
      assert.equal(recorder.calls[0].thinkingLevel, "medium");
      const workerCalls = recorder.calls.filter(c => c.role === "worker");
      assert.ok(workerCalls.length >= 1, `expected Flash-Lite workers for mode=${mode}`);
      assert.ok(workerCalls.every(c => c.model === "gemini-3.5-flash-lite" && c.thinkingLevel === "low"));
    } else {
      assert.equal(recorder.calls[0].role, "worker");
      assert.equal(recorder.calls[0].model, "gemini-3.5-flash-lite");
    }
    const reviewCalls = recorder.calls.filter(c => c.role === "reviewer" || c.role === "blind-solve");
    assert.ok(reviewCalls.length >= 1, `expected Neon review after generation for mode=${mode}`);
    assert.ok(reviewCalls.every(c => c.model === "gemini-4-neon" && c.thinkingLevel === "high"));
    if (mode === "mcq") {
      assert.deepEqual(reviewCalls.map(call => call.role).sort(), ["blind-solve", "reviewer"]);
    }
  }

  recorder.calls.length = 0;
  const quizResponse = await post("/v1/study", {
    task: "quiz",
    input: "The right ventricle pumps deoxygenated blood through the pulmonary valve into the pulmonary trunk."
  });
  assert.equal(quizResponse.status, 200);
  const quizPayload = await quizResponse.json();
  assert.equal(quizPayload.model, "gemini-3.5-flash-lite");
  assert.equal(quizPayload.orchestratorModel, "gemini-4-neon");
  assert.equal(quizPayload.reviewModel, "gemini-4-neon");
  assert.equal(recorder.calls[0].role, "orchestrator");
  assert.equal(recorder.calls[0].model, "gemini-4-neon");
  assert.ok(recorder.calls.some(c => c.role === "worker" && c.model === "gemini-3.5-flash-lite"));
  assert.ok(recorder.calls.filter(c => c.role === "reviewer" || c.role === "blind-solve").every(c => c.model === "gemini-4-neon"));
});

test("paid Neon orchestrator fans out parallel Gemini 3.5 Flash-Lite worker instances concurrently", async t => {
  let inFlightWorkers = 0;
  let peakParallelWorkers = 0;
  const stageOrder = [];

  const send = async (url, request) => {
    const { model, fields, text, role } = extractGeminiRequest(url, request);
    if (role === "orchestrator" && fields.concepts) {
      stageOrder.push("orchestrator:" + model);
      return geminiJsonResponse(model, {
        title: "Cardiopulmonary physiology",
        requestedCount: 18,
        concepts: Array.from({ length: 18 }, (_, i) => ({
          topic: "Physiology",
          objective: `Distinct objective ${i + 1}`
        }))
      });
    }
    if (role === "worker" && fields.questions) {
      inFlightWorkers++;
      peakParallelWorkers = Math.max(peakParallelWorkers, inFlightWorkers);
      stageOrder.push("worker:" + model);
      await new Promise(resolve => setTimeout(resolve, 25));
      inFlightWorkers--;
      const { concepts } = JSON.parse(text);
      return geminiJsonResponse(model, {
        title: "Cardiopulmonary physiology",
        questions: concepts.map(({ objective }, conceptIndex) => ({
          conceptIndex,
          stem: `Which mechanism explains ${objective}?`,
          options: ["Right ventricle", "Left atrium", "Tendon", "Optic nerve"],
          key: 0,
          explanation: `Explains ${objective}.`
        }))
      });
    }
    if (role === "reviewer" && fields.items) {
      stageOrder.push("reviewer:" + model);
      const parsed = JSON.parse(text);
      if (parsed.questions) {
        return geminiJsonResponse(model, {
          items: parsed.questions.map(q => ({ i: q.i, choice: 0, reason: "Verified blind." }))
        });
      }
      return geminiJsonResponse(model, {
        items: parsed.items.map(item => ({ i: item.i, risk: 1, issues: [], evidence: "none", citations: [], highStakes: false }))
      });
    }
    return providerFixture(url, request);
  };

  const server = createStudyServer({
    paidGemini: { apiKey: "gem-paid-parallel", parallelWorkers: 6 },
    dailyLimit: 80,
    send
  });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());

  const res = await fetch(`http://127.0.0.1:${server.address().port}/v1/study`, {
    method: "POST",
    headers: { "content-type": "application/json", "x-study-tier": "paid" },
    body: JSON.stringify({
      task: "generate",
      mode: "mcq",
      mcq: { count: 18, difficulty: "exam" },
      input: "Detailed cardiopulmonary lecture notes."
    })
  });
  assert.equal(res.status, 200);
  const payload = await res.json();
  assert.equal(payload.tier, "paid");
  assert.equal(payload.orchestratorModel, "gemini-4-neon");
  assert.equal(payload.model, "gemini-3.5-flash-lite");
  assert.equal(payload.reviewModel, "gemini-4-neon");
  assert.equal(payload.draft.questions.length, 18);
  assert.equal(payload.parallelWorkers, 6);
  // Prove real concurrency: multiple Flash-Lite instances ran in parallel simultaneously
  assert.ok(peakParallelWorkers >= 4, `Expected >=4 concurrent Flash-Lite workers, saw ${peakParallelWorkers}`);
  // Orchestrator ran first, workers in the middle, Neon reviewer after
  assert.equal(stageOrder[0], "orchestrator:gemini-4-neon");
  assert.ok(stageOrder.slice(1, 7).every(s => s === "worker:gemini-3.5-flash-lite"));
  assert.ok(stageOrder.slice(7).every(s => s === "reviewer:gemini-4-neon"));
});

test("paid Neon orchestrator generates and verifies 200 MCQs in 1 parallel worker wave + 1 parallel review wave", async t => {
  let inFlightWorkers = 0;
  let peakWorkers = 0;
  let inFlightReviewers = 0;
  let peakReviewers = 0;

  const send = async (url, request) => {
    const { model, fields, text, role } = extractGeminiRequest(url, request);
    if (role === "orchestrator" && fields.concepts) {
      return geminiJsonResponse(model, {
        title: "Comprehensive 200-question medical exam",
        requestedCount: 200,
        concepts: Array.from({ length: 200 }, (_, i) => ({
          topic: `Topic ${(i % 10) + 1}`,
          objective: `High-yield medical concept ${i + 1}`
        }))
      });
    }
    if (role === "worker" && fields.questions) {
      inFlightWorkers++;
      peakWorkers = Math.max(peakWorkers, inFlightWorkers);
      await new Promise(resolve => setTimeout(resolve, 25));
      inFlightWorkers--;
      const { concepts } = JSON.parse(text);
      return geminiJsonResponse(model, {
        title: "Comprehensive 200-question medical exam",
        questions: concepts.map(({ objective }, conceptIndex) => ({
          conceptIndex,
          stem: `Which clinical finding defines ${objective}?`,
          options: ["LAD occlusion", "RCA occlusion", "Dressler syndrome", "Free wall rupture"],
          key: 0,
          explanation: `Directly grounded in notes for ${objective}.`
        }))
      });
    }
    if (role === "reviewer" && fields.items) {
      inFlightReviewers++;
      peakReviewers = Math.max(peakReviewers, inFlightReviewers);
      await new Promise(resolve => setTimeout(resolve, 20));
      inFlightReviewers--;
      const parsed = JSON.parse(text);
      if (parsed.questions) {
        return geminiJsonResponse(model, {
          items: parsed.questions.map(q => ({ i: q.i, choice: 0, reason: "Blind match." }))
        });
      }
      return geminiJsonResponse(model, {
        items: parsed.items.map(item => ({ i: item.i, risk: 1, issues: [], evidence: "none", citations: [], highStakes: false }))
      });
    }
    return providerFixture(url, request);
  };

  const server = createStudyServer({
    paidGemini: { apiKey: "gem-paid-200" },
    send
  });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());

  const started = Date.now();
  const res = await fetch(`http://127.0.0.1:${server.address().port}/v1/study`, {
    method: "POST",
    headers: { "content-type": "application/json", "x-study-tier": "paid" },
    body: JSON.stringify({
      task: "generate",
      mode: "mcq",
      mcq: { count: 200, difficulty: "exam" },
      input: "Comprehensive medical lecture PDF notes covering cardiology, pulmonology, nephrology, and neurology."
    })
  });
  const elapsedMs = Date.now() - started;
  assert.equal(res.status, 200);
  const payload = await res.json();
  assert.equal(payload.tier, "paid");
  assert.equal(payload.orchestratorModel, "gemini-4-neon");
  assert.equal(payload.model, "gemini-3.5-flash-lite");
  assert.equal(payload.reviewModel, "gemini-4-neon");
  assert.equal(payload.draft.questions.length, 200);
  assert.equal(payload.verification.length, 200);
  assert.equal(payload.held.length, 0);
  assert.equal(payload.parallelWorkers, 20);
  // Single-wave concurrency proof: all 20 workers ran in parallel and all 10 review batches ran in parallel!
  assert.ok(peakWorkers >= 18, `Expected ~20 concurrent Flash-Lite workers, saw ${peakWorkers}`);
  assert.ok(peakReviewers >= 10, `Expected >=10 concurrent Neon review calls, saw ${peakReviewers}`);
  assert.ok(elapsedMs < 500, `200-question single-wave pipeline should complete in ~1 wave latency, took ${elapsedMs}ms`);
});

test("clinical study, coaching twin, and voice review cards generate with 3.5 Flash-Lite then review with Gemini 4 Neon", async t => {
  const recorder = recordPipeline(({ model, fields, role }) => {
    if (role === "worker" && fields.score) {
      return geminiJsonResponse(model, {
        score: 88,
        feedback: "Clear circulation pathway.",
        strengths: ["Right ventricle outflow"],
        gaps: ["Pulmonary valve"],
        nextPractice: "Name the valve explicitly.",
        reviewCards: [{
          front: "Which valve guards the right ventricular outflow tract?",
          back: "Pulmonary valve",
          why: "It opens into the pulmonary trunk."
        }]
      });
    }
  });
  const server = createStudyServer({ apiKey: "gem-paid-test", dailyLimit: 50, send: recorder.send });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());
  const post = (route, body) => fetch(`http://127.0.0.1:${server.address().port}${route}`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify(body)
  });

  recorder.calls.length = 0;
  const lensRes = await post("/v1/clinical-study", {
    task: "lens",
    type: "mcq",
    material: "Which chamber pumps into the pulmonary trunk?",
    options: ["Right ventricle", "Left atrium", "Left ventricle"]
  });
  assert.equal(lensRes.status, 200);
  const lensData = await lensRes.json();
  assert.equal(lensData.model, "gemini-3.5-flash-lite");
  assert.equal(lensData.reviewModel, "gemini-4-neon");
  assert.equal(recorder.calls[0].model, "gemini-3.5-flash-lite");
  assert.deepEqual(recorder.calls.slice(1).map(c => c.model), ["gemini-4-neon", "gemini-4-neon"]);

  recorder.calls.length = 0;
  const twinRes = await post("/v1/question-coaching", {
    task: "twin",
    picked: 0,
    reason: "Mixed up chambers",
    question: {
      stem: "Which chamber pumps blood into the pulmonary trunk?",
      options: ["Left atrium", "Right ventricle", "Left ventricle"],
      key: 1,
      explanation: "The right ventricle sends blood to the lungs."
    }
  });
  assert.equal(twinRes.status, 200);
  const twinData = await twinRes.json();
  assert.equal(twinData.model, "gemini-3.5-flash-lite");
  assert.equal(twinData.reviewModel, "gemini-4-neon");
  assert.equal(recorder.calls[0].model, "gemini-3.5-flash-lite");
  assert.deepEqual(recorder.calls.slice(1).map(c => c.model), ["gemini-4-neon", "gemini-4-neon"]);

  recorder.calls.length = 0;
  const voiceRes = await post("/v1/voice", {
    task: "explain",
    topic: "Pulmonary circulation",
    transcript: "Blood leaves the right ventricle for the lungs.",
    material: "The right ventricle pumps blood through the pulmonary valve."
  });
  assert.equal(voiceRes.status, 200);
  const voiceData = await voiceRes.json();
  assert.equal(voiceData.model, "gemini-3.5-flash-lite");
  assert.equal(voiceData.reviewModel, "gemini-4-neon");
  assert.deepEqual(recorder.calls.map(c => c.model), ["gemini-3.5-flash-lite", "gemini-4-neon"]);
});

test("Gemini 4 Neon reviewer holds an incorrect Flash-Lite draft and reports clear access errors", async t => {
  const recorder = recordPipeline(({ model, text, role }) => {
    if (role === "reviewer") {
      const input = JSON.parse(text);
      return geminiJsonResponse(model, {
        items: input.items.map(({ i }) => ({
          i,
          risk: i === 0 ? 4 : 1,
          issues: i === 0 ? ["Key contradicts the lecture excerpt."] : [],
          evidence: "none",
          citations: [],
          highStakes: false
        }))
      });
    }
  });
  const server = createStudyServer({ apiKey: "gem-paid-test", send: recorder.send });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());
  const response = await fetch(`http://127.0.0.1:${server.address().port}/v1/study`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({
      task: "generate",
      mode: "mcq",
      input: "The right ventricle pumps blood through the pulmonary valve into the pulmonary trunk."
    })
  });
  assert.equal(response.status, 200);
  const payload = await response.json();
  assert.equal(payload.orchestratorModel, "gemini-4-neon");
  assert.equal(payload.model, "gemini-3.5-flash-lite");
  assert.equal(payload.reviewModel, "gemini-4-neon");
  assert.equal(payload.draft.questions.length, 2);
  assert.equal(payload.held.length, 1);
  assert.equal(payload.held[0].position, 1);
  assert.equal(payload.held[0].report.risk, 4);
  assert.equal(payload.held[0].report.modelReview.provider, "gemini-4-neon");

  const schema = { type: "object", properties: {}, required: [], additionalProperties: false };
  await assert.rejects(
    neonOrchestrate({ system: "s", input: "i", schema, maxTokens: 100 }, {
      apiKey: "bad-key",
      send: async () => new Response(JSON.stringify({ error: { message: "invalid key" } }), { status: 401 })
    }),
    error => error.status === 503 && error.message.includes("Gemini 4 Neon orchestrator")
  );
  await assert.rejects(
    flashLiteGenerate({ system: "s", input: "i", schema, maxTokens: 100 }, {
      apiKey: "bad-key",
      send: async () => new Response(JSON.stringify({ error: { message: "invalid key" } }), { status: 401 })
    }),
    error => error.status === 503 && error.message.includes("Gemini 3.5 Flash-Lite")
  );
  await assert.rejects(
    neonReview({ system: "s", input: "i", schema, maxTokens: 100 }, {
      apiKey: "bad-key",
      send: async () => new Response(JSON.stringify({ error: { message: "invalid key" } }), { status: 401 })
    }),
    error => error.status === 503 && error.message.includes("Gemini 4 Neon reviewer")
  );
});
