import test from "node:test";
import assert from "node:assert/strict";
import { generateVoice, validateVoice } from "./voice.mjs";
import { extractGeminiRequest, geminiJsonResponse } from "../ci/study-test-server.mjs";

const sample = { topic: "Pulmonary circulation", transcript: "Blood travels to the lungs from the right ventricle." };
const resultFor = async (body, result) => generateVoice(validateVoice(body), {
  apiKey: "fixture",
  send: async (url, req) => {
    const { model, system, text } = extractGeminiRequest(url, req);
    assert.equal(model, "gemini-3.5-flash-lite");
    assert.match(system, /fictional medical study exercise/);
    assert.equal(JSON.parse(text).topic, sample.topic);
    return geminiJsonResponse(model, result);
  }
});

test("voice exercises use Gemini 3.5 Flash-Lite and validate scores, roles, and checklist indices", async () => {
  const report = { score: 85, feedback: "Accurate core route.", strengths: ["Right ventricle"], gaps: ["Pulmonary valve"],
    nextPractice: "Add the valve to your explanation.", reviewCards: [{ front: "Which valve?", back: "Pulmonary", why: "It guards the ventricular outflow." }] };
  const explanation = { ...sample, task: "explain" };
  assert.equal((await resultFor(explanation, report)).score, 85);
  await assert.rejects(resultFor(explanation, { ...report, score: 130 }), { status: 502 });
  const station = { ...sample, task: "station", criteria: ["Introduces themselves"], turns: [{ role: "student", text: "I introduce myself." }] };
  assert.deepEqual((await resultFor(station, { feedback: "Introduced yourself", nextPractice: "Check consent", completed: [0] })).completed, [0]);
  await assert.rejects(resultFor(station, { feedback: "Finished", nextPractice: "Repeat", completed: [1] }), { status: 502 });
  assert.throws(() => validateVoice({ ...station, turns: [{ role: "system", text: "Another task" }] }), { status: 400 });
  assert.equal((await resultFor({ ...sample, task: "patient" }, { response: "I’m ready to start." })).response, "I’m ready to start.");
});
