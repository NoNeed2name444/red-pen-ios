import assert from "node:assert/strict";
import test from "node:test";
import { coachQuestion, validateCoaching } from "./question-coaching.mjs";
import { providerFixture } from "../ci/study-test-server.mjs";

const question = { stem: "Which chamber pumps blood into the pulmonary trunk?",
  options: ["Left atrium", "Right ventricle", "Left ventricle"], key: 1,
  explanation: "The right ventricle sends blood to the lungs." };
const offlineCheck = { apiKey: "fixture-only", send: providerFixture };

test("coaching sends a structured, text-only hint request to Opus", async () => {
  const input = validateCoaching({ task: "hint", question: { ...question, image: "ignored" } });
  const reply = await coachQuestion(input, {
    ...offlineCheck, send(url, request) {
      const payload = JSON.parse(request.body);
      assert.equal(payload.model, "claude-haiku-5-5");
      assert.deepEqual(Object.keys(JSON.parse(payload.messages[0].content)), ["stem", "options", "correctAnswer", "explanation"]);
      assert.match(payload.system, /Avoid naming/);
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
      const context = JSON.parse(JSON.parse(request.body).messages[0].content);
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
      return Response.json({ model: "claude-haiku-5-5", stop_reason: "end_turn",
        content: [{ type: "text", text: JSON.stringify(draft) }] });
    }
  }, false), { status: 422 });
});
