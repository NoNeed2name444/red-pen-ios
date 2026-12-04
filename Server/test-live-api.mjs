#!/usr/bin/env node
import assert from "node:assert/strict";
import { createStudyServer } from "./server.mjs";
import { generationModel, haiku, opus, reviewModel } from "./opus.mjs";

const apiKey = process.env.ANTHROPIC_API_KEY?.trim();
if (!apiKey) {
  console.error("ANTHROPIC_API_KEY is not set. Export your paid Anthropic API key to test the live Haiku 5.5 -> Opus 5.5 pipeline.");
  process.exit(1);
}

const pingSchema = {
  type: "object",
  properties: { status: { type: "string" }, answer: { type: "string" } },
  required: ["status", "answer"],
  additionalProperties: false
};

async function run() {
  console.log(`1/3 Checking live Anthropic API connection for generation (${generationModel})...`);
  const haikuPing = await haiku({
    system: "Respond strictly in JSON matching the schema.",
    input: "Set status to ok and answer to which chamber pumps blood into the pulmonary trunk.",
    schema: pingSchema,
    maxTokens: 512
  }, { apiKey, live: true, signal: AbortSignal.timeout(45000) });
  assert.ok(typeof haikuPing.status === "string" && haikuPing.answer.trim().length > 0);
  console.log(`    OK ${generationModel}: ${JSON.stringify(haikuPing)}`);

  console.log(`2/3 Checking live Anthropic API connection for reviewer (${reviewModel})...`);
  const opusPing = await opus({
    system: "Respond strictly in JSON matching the schema.",
    input: "Verify whether the right ventricle pumps blood into the pulmonary trunk. Set status to ok and summarize in answer.",
    schema: pingSchema,
    maxTokens: 1024
  }, { apiKey, live: true, signal: AbortSignal.timeout(60000) });
  assert.ok(typeof opusPing.status === "string" && opusPing.answer.trim().length > 0);
  console.log(`    OK ${reviewModel}: ${JSON.stringify(opusPing)}`);

  console.log("3/3 Running live end-to-end server pipeline (Haiku 5.5 generation -> Opus 5.5 review)...");
  const trace = [];
  const tracedFetch = async (url, request) => {
    const body = JSON.parse(request.body);
    const fields = body.output_config?.format?.schema?.properties ?? {};
    const stage = fields.items ? "review" : "generate";
    const started = Date.now();
    const response = await fetch(url, request);
    const elapsedMs = Date.now() - started;
    trace.push({ stage, model: body.model, status: response.status, elapsedMs });
    return response;
  };

  const server = createStudyServer({ apiKey, send: tracedFetch, evidenceFetch: fetch, dailyLimit: 20 });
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
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        task: "generate",
        mode: "mcq",
        mcq: { count: 1, difficulty: "foundation" },
        input: "The right ventricle pumps deoxygenated blood through the pulmonary valve into the pulmonary trunk toward the lungs. The left atrium receives oxygenated blood returning from the lungs via the pulmonary veins."
      })
    });
    const body = await response.json();
    assert.equal(response.status, 200, `Unexpected HTTP ${response.status}: ${JSON.stringify(body)}`);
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

    console.log("    OK end-to-end pipeline trace:", JSON.stringify(trace));
    console.log(`    OK result: kept=${kept}, held=${held}, reviewProvider=${reports[0].modelReview.provider}, risk=${reports[0].risk}`);
  } finally {
    server.close();
  }
}

run().catch(error => {
  console.error("Live API pipeline test failed:", error);
  process.exit(1);
});
