#!/usr/bin/env node
import assert from "node:assert/strict";
import { createStudyServer } from "./server.mjs";
import { generationModel, haiku, opus, reviewModel } from "./opus.mjs";
import { configuredFreeProviders, freeConfigFromEnv } from "./providers.mjs";

const apiKey = process.env.ANTHROPIC_API_KEY?.trim();
const freeProviders = freeConfigFromEnv(process.env);
const freeChain = configuredFreeProviders(freeProviders);

if (!apiKey && !freeChain.length) {
  console.error("Set ANTHROPIC_API_KEY and/or free-tier keys (GEMINI_API_KEY, FIREBASE_API_KEY+FIREBASE_PROJECT_ID, CLOUDFLARE_ACCOUNT_ID+CLOUDFLARE_API_TOKEN).");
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
  console.log(`=== Paid Tier Live Check (${generationModel} -> ${reviewModel}) ===`);
  console.log(`1/3 Direct live check for generation (${generationModel})...`);
  const haikuPing = await haiku({
    system: "Respond strictly in JSON matching the schema.",
    input: "Set status to ok and answer to which chamber pumps blood into the pulmonary trunk.",
    schema: pingSchema,
    maxTokens: 1024
  }, { apiKey, send: loggingFetch, live: true, signal: AbortSignal.timeout(45000) });
  assert.ok(typeof haikuPing.status === "string" && haikuPing.answer.trim().length > 0);
  console.log(`    OK ${generationModel}: ${JSON.stringify(haikuPing)}`);

  console.log(`2/3 Direct live check for reviewer (${reviewModel})...`);
  const opusPing = await opus({
    system: "Respond strictly in JSON matching the schema.",
    input: "Verify whether the right ventricle pumps blood into the pulmonary trunk. Set status to ok and summarize in answer.",
    schema: pingSchema,
    maxTokens: 1536
  }, { apiKey, send: loggingFetch, live: true, signal: AbortSignal.timeout(60000) });
  assert.ok(typeof opusPing.status === "string" && opusPing.answer.trim().length > 0);
  console.log(`    OK ${reviewModel}: ${JSON.stringify(opusPing)}`);

  console.log("3/3 End-to-end live server pipeline (Haiku 5.5 generation -> Opus 5.5 review)...");
  const trace = [];
  const tracedFetch = async (url, request) => {
    const body = JSON.parse(request.body);
    const fields = body.output_config?.format?.schema?.properties ?? {};
    const stage = fields.items ? "review" : "generate";
    const started = Date.now();
    const response = await loggingFetch(url, request);
    trace.push({ stage, model: body.model, status: response.status, elapsedMs: Date.now() - started });
    return response;
  };

  const server = createStudyServer({ apiKey, freeProviders, send: tracedFetch, evidenceFetch: fetch, dailyLimit: 20 });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  try {
    const base = `http://127.0.0.1:${server.address().port}`;
    const health = await fetch(`${base}/health`).then(r => r.json());
    assert.equal(health.model, generationModel);
    assert.equal(health.generationModel, generationModel);
    assert.equal(health.reviewModel, reviewModel);
    assert.equal(health.configured, true);

    const response = await fetch(`${base}/v1/study`, {
      method: "POST",
      headers: { "content-type": "application/json", "x-study-tier": "paid" },
      body: JSON.stringify({
        task: "generate",
        mode: "mcq",
        mcq: { count: 1, difficulty: "foundation" },
        input: "The right ventricle pumps deoxygenated blood through the pulmonary valve into the pulmonary trunk toward the lungs. The left atrium receives oxygenated blood returning from the lungs via the pulmonary veins."
      })
    });
    const body = await response.json();
    assert.equal(response.status, 200, `Unexpected HTTP ${response.status}: ${JSON.stringify(body)}`);
    assert.equal(body.tier, "paid");
    assert.equal(body.model, generationModel);
    assert.equal(body.reviewModel, reviewModel);
    assert.ok(trace.length >= 2, `Expected generation + review calls, got: ${JSON.stringify(trace)}`);
    assert.equal(trace[0].stage, "generate");
    assert.equal(trace[0].model, generationModel);
    assert.equal(trace[0].status, 200);
    assert.ok(trace.slice(1).every(call => call.stage === "review" && call.model === reviewModel && call.status === 200),
      `Unexpected review trace: ${JSON.stringify(trace)}`);

    const kept = body.draft.questions.length;
    const held = body.held.length;
    assert.equal(kept + held, 1);
    const reports = [...body.verification, ...body.held.map(entry => entry.report)];
    assert.ok(reports.every(report => report.modelReview?.provider === reviewModel && report.risk !== null));

    console.log("    OK paid trace:", JSON.stringify(trace));
    console.log(`    OK paid result: kept=${kept}, held=${held}, reviewProvider=${reports[0].modelReview.provider}, risk=${reports[0].risk}`);
  } finally {
    server.close();
  }
}

async function testFreePipeline() {
  console.log(`=== Free Tier Live Check (${[...new Set(freeChain.map(p => `${p.kind}:${p.transport}`))].join(", ")}) ===`);
  const trace = [];
  const tracedFetch = async (url, request) => {
    const started = Date.now();
    const response = await loggingFetch(url, request);
    const provider = url.includes("firebasevertexai") ? "firebase-gemini"
      : url.includes("firebaseappcheck") ? "firebase-appcheck"
      : url.includes("generativelanguage") ? "aistudio-gemini"
      : url.includes("api.cloudflare.com") ? "workers-ai"
      : "other";
    const modelMatch = url.match(/\/models\/([^:]+):generateContent/) || url.match(/\/ai\/run\/(.+)$/);
    trace.push({ provider, model: modelMatch ? decodeURIComponent(modelMatch[1]) : "", status: response.status, elapsedMs: Date.now() - started });
    return response;
  };

  const server = createStudyServer({ freeProviders, send: tracedFetch, evidenceFetch: fetch, freeDailyLimit: 20 });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  try {
    const base = `http://127.0.0.1:${server.address().port}`;
    const health = await fetch(`${base}/health`).then(r => r.json());
    assert.equal(health.freeTier.configured, true);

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
    console.log(`    OK free result: model=${body.model}, recallQuestion=${JSON.stringify(body.answer.recallQuestion)}`);
  } finally {
    server.close();
  }
}

async function run() {
  let failed = false;
  if (apiKey) {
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
