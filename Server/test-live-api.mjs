#!/usr/bin/env node
import assert from "node:assert/strict";
import { createStudyServer } from "./server.mjs";
import {
  configuredFreeProviders,
  flashLiteGenerate,
  freeConfigFromEnv,
  generationModel,
  isPaidGeminiConfigured,
  neonOrchestrate,
  neonReview,
  orchestratorModel,
  paidGeminiConfigFromEnv,
  reviewModel
} from "./providers.mjs";

const paidGemini = paidGeminiConfigFromEnv(process.env);
const hasPaid = isPaidGeminiConfigured({ paidGemini });
const freeProviders = freeConfigFromEnv(process.env);
const freeChain = configuredFreeProviders(freeProviders);

if (!hasPaid && !freeChain.length) {
  console.error("Set PAID_GEMINI_API_KEY / GEMINI_API_KEY (for paid Neon + parallel 3.5 Flash-Lite) and/or LOCAL_LLM_BASE_URL (for instant local MedGemma 2 free tier).");
  process.exit(1);
}

const pingSchema = {
  type: "object",
  properties: { status: { type: "string" }, answer: { type: "string" } },
  required: ["status", "answer"],
  additionalProperties: false
};

async function loggingFetch(url, request) {
  const response = await fetch(url, request);
  if (!response.ok) {
    const clone = response.clone();
    const snippet = (await clone.text().catch(() => "")).slice(0, 400);
    const safeUrl = url.split("?")[0].replace(/\/projects\/[^/]+\//, "/projects/<project>/").replace(/\/accounts\/[^/]+\//, "/accounts/<account>/");
    console.error(`    [HTTP ${response.status}] ${safeUrl}: ${snippet}`);
  }
  return response;
}

async function testPaidPipeline() {
  console.log(`=== Paid Tier Live Check (${orchestratorModel} orchestrator -> parallel ${generationModel} -> ${reviewModel} reviewer) ===`);
  console.log(`1/4 Direct live check for Neon orchestrator (${orchestratorModel})...`);
  const orchPing = await neonOrchestrate({
    system: "Respond strictly in JSON matching the schema.",
    input: "Set status to ok and answer to which chamber pumps blood into the pulmonary trunk.",
    schema: pingSchema,
    maxTokens: 512
  }, { paidGemini, send: loggingFetch, signal: AbortSignal.timeout(45000) });
  assert.ok(typeof orchPing.data.status === "string" && orchPing.data.answer.trim().length > 0);
  console.log(`    OK ${orchestratorModel}: ${JSON.stringify(orchPing.data)}`);

  console.log(`2/4 Direct live check for worker (${generationModel})...`);
  const workerPing = await flashLiteGenerate({
    system: "Respond strictly in JSON matching the schema.",
    input: "Set status to ok and answer to which valve separates the right ventricle from the pulmonary trunk.",
    schema: pingSchema,
    maxTokens: 512
  }, { paidGemini, send: loggingFetch, signal: AbortSignal.timeout(30000) });
  assert.ok(typeof workerPing.data.status === "string" && workerPing.data.answer.trim().length > 0);
  console.log(`    OK ${generationModel}: ${JSON.stringify(workerPing.data)}`);

  console.log(`3/4 Direct live check for Neon reviewer (${reviewModel})...`);
  const reviewPing = await neonReview({
    system: "Respond strictly in JSON matching the schema.",
    input: "Verify whether the right ventricle pumps blood into the pulmonary trunk. Set status to ok and summarize in answer.",
    schema: pingSchema,
    maxTokens: 1024
  }, { paidGemini, send: loggingFetch, signal: AbortSignal.timeout(60000) });
  assert.ok(typeof reviewPing.data.status === "string" && reviewPing.data.answer.trim().length > 0);
  console.log(`    OK ${reviewModel}: ${JSON.stringify(reviewPing.data)}`);

  console.log("4/4 End-to-end live server pipeline (Neon orchestrator -> parallel 3.5 Flash-Lite -> Neon reviewer)...");
  const trace = [];
  const tracedFetch = async (url, request) => {
    const role = request.headers?.["x-stethoscore-role"] ?? "other";
    const modelMatch = url.match(/\/models\/([^:]+):generateContent/);
    const model = modelMatch ? decodeURIComponent(modelMatch[1]) : "";
    const started = Date.now();
    const response = await loggingFetch(url, request);
    trace.push({ role, model, status: response.status, elapsedMs: Date.now() - started });
    return response;
  };

  const server = createStudyServer({ paidGemini, freeProviders, send: tracedFetch, evidenceFetch: fetch, dailyLimit: 30 });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  try {
    const base = `http://127.0.0.1:${server.address().port}`;
    const health = await fetch(`${base}/health`).then(r => r.json());
    assert.equal(health.orchestratorModel, orchestratorModel);
    assert.equal(health.generationModel, generationModel);
    assert.equal(health.reviewModel, reviewModel);
    assert.equal(health.configured, true);

    const response = await fetch(`${base}/v1/study`, {
      method: "POST",
      headers: { "content-type": "application/json", "x-study-tier": "paid" },
      body: JSON.stringify({
        task: "generate",
        mode: "mcq",
        mcq: { count: 4, difficulty: "foundation" },
        input: "The right ventricle pumps deoxygenated blood through the pulmonary valve into the pulmonary trunk toward the lungs. The left atrium receives oxygenated blood returning from the lungs via the pulmonary veins. The mitral valve separates the left atrium from the left ventricle, and the aortic valve guards the left ventricular outflow tract."
      })
    });
    const body = await response.json();
    assert.equal(response.status, 200, `Unexpected HTTP ${response.status}: ${JSON.stringify(body)}`);
    assert.equal(body.tier, "paid");
    assert.equal(body.orchestratorModel, orchestratorModel);
    assert.equal(body.model, generationModel);
    assert.equal(body.reviewModel, reviewModel);
    console.log("    OK paid trace:", JSON.stringify(trace));
    console.log(`    OK paid result: parallelWorkers=${body.parallelWorkers}, kept=${body.draft.questions.length}, held=${body.held.length}`);
  } finally {
    server.close();
  }
}

async function testFreePipeline() {
  console.log(`=== Free Tier Instant Live Check (${[...new Set(freeChain.map(p => `${p.kind}:${p.transport}`))].join(", ")}) ===`);
  const trace = [];
  const tracedFetch = async (url, request) => {
    const started = Date.now();
    const response = await loggingFetch(url, request);
    const provider = url.includes("/chat/completions") ? "local"
      : url.includes("firebasevertexai") ? "firebase-gemini"
        : url.includes("firebaseappcheck") ? "firebase-appcheck"
          : url.includes("generativelanguage") ? "aistudio-gemini"
            : url.includes("api.cloudflare.com") ? "workers-ai"
              : "other";
    let model = "";
    const modelMatch = url.match(/\/models\/([^:]+):generateContent/) || url.match(/\/ai\/run\/(.+)$/);
    if (modelMatch) model = decodeURIComponent(modelMatch[1]);
    else if (provider === "local" && typeof request?.body === "string") {
      try { model = JSON.parse(request.body).model || ""; } catch {}
    }
    trace.push({ provider, model, status: response.status, elapsedMs: Date.now() - started });
    return response;
  };

  const server = createStudyServer({ freeProviders, send: tracedFetch, evidenceFetch: fetch, freeDailyLimit: 20 });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  try {
    const base = `http://127.0.0.1:${server.address().port}`;
    const health = await fetch(`${base}/health`).then(r => r.json());
    assert.equal(health.freeTier.configured, true);
    assert.equal(health.freeTier.instant, true);
    assert.deepEqual(health.freeTier.limits, { questions: 40, cards: 40, cases: 10 });

    const response = await fetch(`${base}/v1/study`, {
      method: "POST",
      headers: { "content-type": "application/json", "x-study-tier": "free" },
      body: JSON.stringify({
        task: "ask",
        input: "Which heart chamber pumps deoxygenated blood into the pulmonary trunk?"
      })
    });
    const body = await response.json();
    console.log("    Free trace:", JSON.stringify(trace));
    assert.equal(response.status, 200, `Free tier failed HTTP ${response.status}: ${JSON.stringify(body)}`);
    assert.equal(body.tier, "free");
    assert.ok(typeof body.model === "string" && body.model.length > 0);
    assert.ok(typeof body.answer?.explanation === "string" && body.answer.explanation.length > 0);
    console.log(`    OK free instant result: model=${body.model}, recallQuestion=${JSON.stringify(body.answer.recallQuestion)}`);
  } finally {
    server.close();
  }
}

async function run() {
  let failed = false;
  if (hasPaid) {
    try {
      await testPaidPipeline();
    } catch (error) {
      console.error("Paid pipeline failed:", error);
      failed = true;
    }
  }
  if (freeChain.length) {
    try {
      await testFreePipeline();
    } catch (error) {
      console.error("Free pipeline failed:", error);
      failed = true;
    }
  }
  if (failed) process.exit(1);
}

run();
