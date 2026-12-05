import assert from "node:assert/strict";
import test from "node:test";
import { coachQuestion, validateCoaching } from "./question-coaching.mjs";
import { extractGeminiRequest, geminiJsonResponse, providerFixture } from "../ci/study-test-server.mjs";

const question = { stem: "Which chamber pumps blood into the pulmonary trunk?",
  options: ["Left atrium", "Right ventricle", "Left ventricle"], key: 1,
  explanation: "The right ventricle sends blood to the lungs." };
const offlineCheck = { apiKey: "fixture-only", send: providerFixture };

test("coaching sends a structured, text-only hint request to Gemini 3.5 Flash-Lite", async () => {
  const input = validateCoaching({ task: "hint", question: { ...question, image: "ignored" } });
  const reply = await coachQuestion(input, {
    ...offlineCheck, send(url, request) {
      const { model, system, text } = extractGeminiRequest(url, request);
      assert.equal(model, "gemini-3.5-flash-lite");
      assert.deepEqual(Object.keys(JSON.parse(text)), ["stem", "options", "correctAnswer", "explanation"]);
      assert.match(system, /Avoid naming/);
      return providerFixture(url, request);
    }
  }, false);
  assert.match(reply.hint, /direction of flow/);
});

test("a twin must follow a wrong answer and must change the scenario", async () => {
  assert.throws(() => validateCoaching({ task: "twin", question, picked: question.key }), { status: 400 });
  const input = validateCoaching({ task: "twin", question, picked: 0, reason: "Misread the question" });
  const result = await coachQuestion(input, {
    ...offlineCheck, send(url, request) {
      const context = JSON.parse(extractGeminiRequest(url, request).text);
      assert.equal(context.missedChoice, question.options[0]);
      assert.equal(context.mistakeReason, "Misread the question");
      return providerFixture(url, request);
    }
  }, false);
  assert.equal(result.question.options.length, 5);
  assert.notEqual(result.question.stem, question.stem);
  assert.ok(result.verification);
  await assert.rejects(coachQuestion(input, {
    ...offlineCheck, send() {
      const draft = { ...question, options: [...question.options, "Right atrium", "Coronary sinus"] };
      return geminiJsonResponse("gemini-3.5-flash-lite", draft);
    }
  }, false), { status: 422 });
});
