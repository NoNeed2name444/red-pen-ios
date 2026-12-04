import assert from "node:assert/strict";
import test from "node:test";
import { createStudyServer } from "./server.mjs";
import { generationModel, haiku, opus, reviewModel } from "./opus.mjs";
import { modes } from "./generation.mjs";
import { providerFixture } from "../ci/study-test-server.mjs";

function recordPipeline(override) {
  const calls = [];
  const send = async (url, request) => {
    const body = JSON.parse(request.body);
    const fields = body.output_config.format.schema.properties;
    const role = fields.items
      ? (JSON.parse(body.messages[0].content).questions ? "blind-solve" : "review")
      : "generate";
    calls.push({
      url,
      apiKey: request.headers["x-api-key"],
      anthropicVersion: request.headers["anthropic-version"],
      model: body.model,
      role
    });
    if (override) {
      const custom = await override({ url, request, body, role, calls });
      if (custom) return custom;
    }
    return providerFixture(url, request);
  };
  return { calls, send };
}

test("health reports Haiku 5.5 for generation and Opus 5.5 for review", async t => {
  const server = createStudyServer({ apiKey: "sk-ant-test-key", send: providerFixture });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());
  const response = await fetch(`http://127.0.0.1:${server.address().port}/health`);
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), {
    model: "claude-haiku-5-5",
    generationModel: "claude-haiku-5-5",
    reviewModel: "claude-opus-5-5",
    configured: true,
    freeTier: {
      configured: false,
      providers: [],
      models: []
    }
  });
});

test("study generation pipeline calls Haiku 5.5 first and Opus 5.5 as reviewer after for all modes and quiz", async t => {
  const recorder = recordPipeline();
  const server = createStudyServer({ apiKey: "sk-ant-paid-test", dailyLimit: 50, send: recorder.send });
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
    assert.ok(payload.verification.every(report => report.modelReview.provider === "claude-opus-5-5"));

    assert.equal(recorder.calls[0].role, "generate");
    assert.equal(recorder.calls[0].model, "claude-haiku-5-5");
    assert.equal(recorder.calls[0].apiKey, "sk-ant-paid-test");
    assert.equal(recorder.calls[0].anthropicVersion, "2023-06-01");
    const reviewCalls = recorder.calls.slice(1);
    assert.ok(reviewCalls.length >= 1, `expected Opus review after Haiku generation for mode=${mode}`);
    assert.ok(reviewCalls.every(call => call.model === "claude-opus-5-5" && call.role !== "generate"));
    if (mode === "mcq") {
      assert.deepEqual(reviewCalls.map(call => call.role).sort(), ["blind-solve", "review"]);
    }
  }

  recorder.calls.length = 0;
  const quizResponse = await post("/v1/study", {
    task: "quiz",
    input: "The right ventricle pumps deoxygenated blood through the pulmonary valve into the pulmonary trunk."
  });
  assert.equal(quizResponse.status, 200);
  const quizPayload = await quizResponse.json();
  assert.equal(quizPayload.model, "claude-haiku-5-5");
  assert.equal(quizPayload.reviewModel, "claude-opus-5-5");
  assert.equal(recorder.calls[0].model, "claude-haiku-5-5");
  assert.deepEqual(recorder.calls.slice(1).map(call => call.model), ["claude-opus-5-5", "claude-opus-5-5"]);
});

test("clinical study, coaching twin, and voice review cards all generate with Haiku 5.5 then review with Opus 5.5", async t => {
  const recorder = recordPipeline(({ body, role }) => {
    const fields = body.output_config.format.schema.properties;
    if (role === "generate" && fields.score) {
      return Response.json({
        model: "claude-haiku-5-5",
        stop_reason: "end_turn",
        content: [{
          type: "text",
          text: JSON.stringify({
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
          })
        }]
      });
    }
  });
  const server = createStudyServer({ apiKey: "sk-ant-paid-test", dailyLimit: 50, send: recorder.send });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());
  const post = (route, body) => fetch(`http://127.0.0.1:${server.address().port}${route}`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify(body)
  });

  // Clinical study: lens
  recorder.calls.length = 0;
  const lensRes = await post("/v1/clinical-study", {
    task: "lens",
    type: "mcq",
    material: "Which chamber pumps into the pulmonary trunk?",
    options: ["Right ventricle", "Left atrium", "Left ventricle"]
  });
  assert.equal(lensRes.status, 200);
  const lensData = await lensRes.json();
  assert.equal(lensData.model, "claude-haiku-5-5");
  assert.equal(lensData.reviewModel, "claude-opus-5-5");
  assert.equal(recorder.calls[0].model, "claude-haiku-5-5");
  assert.deepEqual(recorder.calls.slice(1).map(c => c.model), ["claude-opus-5-5", "claude-opus-5-5"]);

  // Question coaching: twin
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
  assert.equal(twinData.model, "claude-haiku-5-5");
  assert.equal(twinData.reviewModel, "claude-opus-5-5");
  assert.equal(recorder.calls[0].model, "claude-haiku-5-5");
  assert.deepEqual(recorder.calls.slice(1).map(c => c.model), ["claude-opus-5-5", "claude-opus-5-5"]);

  // Voice explain with generated reviewCards
  recorder.calls.length = 0;
  const voiceRes = await post("/v1/voice", {
    task: "explain",
    topic: "Pulmonary circulation",
    transcript: "Blood leaves the right ventricle for the lungs.",
    material: "The right ventricle pumps blood through the pulmonary valve."
  });
  assert.equal(voiceRes.status, 200);
  const voiceData = await voiceRes.json();
  assert.equal(voiceData.model, "claude-haiku-5-5");
  assert.equal(voiceData.reviewModel, "claude-opus-5-5");
  assert.deepEqual(recorder.calls.map(c => c.model), ["claude-haiku-5-5", "claude-opus-5-5"]);
});

test("Opus 5.5 reviewer holds an incorrect Haiku 5.5 draft and reports clear model access errors", async t => {
  const recorder = recordPipeline(({ body, role }) => {
    if (role === "review") {
      const input = JSON.parse(body.messages[0].content);
      return Response.json({
        model: "claude-opus-5-5",
        stop_reason: "end_turn",
        content: [{
          type: "text",
          text: JSON.stringify({
            items: input.items.map(({ i }) => ({
              i,
              risk: i === 0 ? 4 : 1,
              issues: i === 0 ? ["Key contradicts the lecture excerpt."] : [],
              evidence: "none",
              citations: [],
              highStakes: false
            }))
          })
        }]
      });
    }
  });
  const server = createStudyServer({ apiKey: "sk-ant-paid-test", send: recorder.send });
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
  assert.equal(payload.model, "claude-haiku-5-5");
  assert.equal(payload.reviewModel, "claude-opus-5-5");
  assert.equal(payload.draft.questions.length, 2);
  assert.equal(payload.held.length, 1);
  assert.equal(payload.held[0].position, 1);
  assert.equal(payload.held[0].report.risk, 4);
  assert.equal(payload.held[0].report.modelReview.provider, "claude-opus-5-5");
  assert.equal(recorder.calls[0].model, "claude-haiku-5-5");
  assert.deepEqual(recorder.calls.slice(1).map(c => c.model), ["claude-opus-5-5", "claude-opus-5-5"]);

  await assert.rejects(
    haiku({ system: "s", input: "i", schema: { type: "object", properties: {}, required: [], additionalProperties: false }, maxTokens: 100 }, {
      apiKey: "bad-key",
      send: async () => new Response(JSON.stringify({ error: { message: "invalid key" } }), { status: 401 })
    }),
    error => error.status === 503 && error.message.includes("Claude Haiku 5.5")
  );
  await assert.rejects(
    opus({ system: "s", input: "i", schema: { type: "object", properties: {}, required: [], additionalProperties: false }, maxTokens: 100 }, {
      apiKey: "bad-key",
      send: async () => new Response(JSON.stringify({ error: { message: "invalid key" } }), { status: 401 })
    }),
    error => error.status === 503 && error.message.includes("Claude Opus 5.5")
  );
});
