import assert from "node:assert/strict";
import test from "node:test";
import { createStudyServer } from "./server.mjs";
import { validateClinicalStudy, generateClinicalStudy } from "./clinical-study.mjs";
import { extractGeminiRequest, providerFixture } from "../ci/study-test-server.mjs";

const lens = { task: "lens", type: "mcq", material: "Which chamber pumps into the pulmonary trunk?",
  options: ["Right ventricle", "Left atrium", "Left ventricle"] };

test("clinical study uses Gemini 3.5 Flash-Lite and only sends the chosen question text", async t => {
  const server = createStudyServer({ apiKey: "fixture-only", verifyGenerated: false, send(url, request) {
    const { model, text } = extractGeminiRequest(url, request);
    assert.equal(model, "gemini-3.5-flash-lite");
    assert.deepEqual(JSON.parse(text), {
      questionType: "mcq", question: lens.material, options: lens.options
    });
    return providerFixture(url, request);
  } });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());
  const response = await fetch(`http://127.0.0.1:${server.address().port}/v1/clinical-study`, {
    method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ ...lens, unusedPhoto: "not sent" })
  });
  assert.equal(response.status, 200);
  const result = await response.json();
  assert.equal(result.lens.correctIndex, 0);
  assert.equal(result.lens.optionNotes.length, 3);
  assert.equal(result.verification.length, 1);
});

test("Study Lens rejects ambiguous input and can decline when image words are insufficient", async () => {
  for (const payload of [{ ...lens, options: ["Yes", " yes "] }, { ...lens, type: "imageLabel", options: ["a"] },
    { ...lens, type: "unknown" }, { ...lens, material: "" }]) {
    assert.throws(() => validateClinicalStudy(payload), { status: 400 });
  }
  const result = await generateClinicalStudy(validateClinicalStudy({ task: "lens", type: "imageLabel", material: "Label the arrow." }),
    { apiKey: "fixture-only", send: providerFixture }, false);
  assert.equal(result.lens.answered, false);
  assert.equal(result.lens.answer, "");
  assert.match(result.lens.explanation, /diagram/);
});

test("reasoning drafts are structured, checked and get stable identities for saving", async () => {
  for (const task of ["duels", "scripts"]) {
    const result = await generateClinicalStudy(validateClinicalStudy({ task, material: "Compare two inguinal hernias." }),
      { apiKey: "fixture-only", send: providerFixture }, false);
    assert.equal(result.model, "gemini-3.5-flash-lite");
    assert.match(result[task][0].id, /^[0-9a-f-]{36}$/);
    assert.equal(result[task].length, result.verification.length);
    if (task === "duels") assert.deepEqual(result.duels[0].features.map(feature => feature.side), ["a", "b", "both"]);
  }
});
