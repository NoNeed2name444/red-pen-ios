import assert from "node:assert/strict";
import test from "node:test";
import { createStudyServer } from "./server.mjs";
import { generateStudy, model, validateInput } from "./study.mjs";
import { generation, modes } from "./generation.mjs";
import { providerFixture } from "../ci/study-test-server.mjs";

test("all study tasks use the pinned model and the expected schema", async () => {
  for (const task of ["ask", "explain", "quiz"]) {
    const result = await generateStudy(validateInput({ task, input: "Anatomy" }), {
      apiKey: "fixture-only", send: providerFixture
    });
    assert.equal(result.model, "claude-haiku-5-5");
    if (task === "quiz") assert.equal(result.quiz.questions.length, 3);
    else assert.match(result.answer.recallQuestion, /pulmonary trunk/);
  }
});

test("guided tutoring and step-by-step explanations use separate Opus instructions", async () => {
  for (const tutorStyle of ["guided", "steps"]) {
    const result = await generateStudy(validateInput({ task: "explain", input: "Pulmonary flow", tutorStyle }), {
      apiKey: "fixture-only", send(url, request) {
        const body = JSON.parse(request.body);
        assert.equal(body.model, "claude-haiku-5-5");
        assert.equal(JSON.parse(body.messages[0].content).sourceNotes, "Pulmonary flow");
        return providerFixture(url, request);
      }
    });
    assert.equal(result.answer.steps.length, 2);
    assert.equal(Boolean(result.answer.thinkingPrompt), tutorStyle === "guided");
  }
  assert.throws(() => validateInput({ task: "ask", input: "Pulmonary flow", tutorStyle: "unknown" }), { status: 400 });
  assert.throws(() => validateInput({ task: "generate", mode: "mcq", input: "Pulmonary flow", tutorStyle: "steps" }), { status: 400 });
});

test("shared server validates input and honors its call budget", async t => {
  const server = createStudyServer({ apiKey: "fixture-only", send: providerFixture, dailyLimit: 1 });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());
  const url = "http://127.0.0.1:" + server.address().port + "/v1/study";
  const send = body => fetch(url, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) });
  assert.equal((await send({ task: "unknown", input: "Anatomy" })).status, 400);
  assert.equal((await send({ task: "ask", input: "Anatomy" })).status, 200);
  assert.equal((await send({ task: "ask", input: "Anatomy" })).status, 429);
});

test("missing model access and unexpected responses fail explicitly", async () => {
  await assert.rejects(generateStudy({ task: "ask", input: "Anatomy" }, {}), { status: 503 });
  await assert.rejects(generateStudy({ task: "ask", input: "Anatomy" }, {
    apiKey: "fixture-only", send: () => Response.json({ model: "another-model", stop_reason: "end_turn", content: [] })
  }), { status: 502 });
});


test("Opus receives a distinct schema and prompt for every mode", async () => {
  const instructions = new Set();
  for (const mode of modes) {
    const result = await generateStudy(validateInput({ task: "generate", mode, input: "Source lecture example" }), {
      apiKey: "fixture-only", send(url, request) {
        const body = JSON.parse(request.body);
        assert.ok(body.system.includes(generation(mode).instruction));
        assert.equal(body.messages[0].content, "Source lecture example");
        instructions.add(body.system);
        return providerFixture(url, request);
      }
    });
    assert.equal(result.model, "claude-haiku-5-5");
    assert.ok(result.draft[generation(mode).key].length > 0);
  }
  assert.equal(instructions.size, 5);
  assert.throws(() => validateInput({ task: "generate", mode: "book", input: "Anatomy" }), { status: 400 });
  assert.throws(() => validateInput({ task: "generate", mode: "ideas", input: "Anatomy" }), { status: 400 });
});

test("generated cases reject unsafe indexes and invalid time/rubric values", () => {
  const fixture = providerFixture("https://api.anthropic.com/v1/messages", {
    headers: { "anthropic-version": "2023-06-01" },
    body: JSON.stringify({ model: "claude-haiku-5-5", output_config: { format: { type: "json_schema", schema: generation("cases").schema } } })
  });
  return fixture.json().then(reply => {
    const draft = JSON.parse(reply.content[0].text);
    assert.equal(generation("cases").valid(draft), true);
    draft.patients[0].correctStep = 50;
    assert.equal(generation("cases").valid(draft), false);
    draft.patients[0].correctStep = 0;
    draft.patients[0].actions[0].minutes = -1;
    assert.equal(generation("cases").valid(draft), false);
  });
});

test("MCQ settings reach Opus separately from notes and enforce the requested draft size", async () => {
  const request = { task: "generate", mode: "mcq", input: "Cardiac anatomy" };
  const mcq = { count: 5, difficulty: "challenge", customPrompt: " Focus on circulation. " };
  const result = await generateStudy(validateInput({ ...request, mcq }), {
    apiKey: "fixture-only", send(url, providerRequest) {
      const body = JSON.parse(providerRequest.body);
      assert.match(body.system, /exactly 5 items/);
      assert.match(body.system, /multiple reasoning steps/);
      assert.match(body.system, /Follow customInstructions for scope, style, and emphasis/);
      assert.deepEqual(JSON.parse(body.messages[0].content), {
        sourceNotes: "Cardiac anatomy", customInstructions: "Focus on circulation."
      });
      return providerFixture(url, providerRequest);
    }
  });
  assert.equal(result.appliedMCQOptions, true);
  assert.equal(result.draft.questions.length, 5);
  await assert.rejects(generateStudy(validateInput({ ...request, mcq: { ...mcq, count: 10 } }), {
    apiKey: "fixture-only", send: providerFixture
  }), { status: 502 });
  for (const invalid of [{ ...mcq, count: 0 }, { ...mcq, count: 1.2 },
    { ...mcq, difficulty: "unknown" }, { ...mcq, customPrompt: "a".repeat(1001) }]) {
    assert.throws(() => validateInput({ ...request, mcq: invalid }), { status: 400 });
  }
  assert.throws(() => validateInput({ ...request, mode: "anki", mcq }), { status: 400 });
});

test("automatic MCQs cover distinct concepts and follow topic and count instructions", async () => {
  const body = { task: "generate", mode: "mcq", input: "Anatomy lecture source" };
  const mcq = { conceptCoverage: true, difficulty: "challenge" };
  const calls = [];
  const options = {
    apiKey: "fixture-only", send(url, request) {
      const payload = JSON.parse(request.body);
      calls.push({ system: payload.system, input: JSON.parse(payload.messages[0].content) });
      return providerFixture(url, request);
    }
  };
  const automatic = await generateStudy(validateInput({ ...body, mcq }), options);
  assert.equal(automatic.draft.questions.length, 5);
  assert.deepEqual(automatic.coverage, { draftedCount: 5, requestedCount: null });
  assert.match(calls[1].system, /testing that objective alone/);
  assert.match(calls[1].system, /multiple reasoning steps/);

  const customPrompt = "Only circulation. Write 2 questions. Explain every option.";
  const focused = await generateStudy(validateInput({ ...body, mcq: { ...mcq, customPrompt } }), options);
  assert.equal(focused.draft.questions.length, 2);
  assert.equal(focused.coverage.requestedCount, 2);
  assert.equal(calls[2].input.customInstructions, customPrompt);
  assert.equal(calls[3].input.customInstructions, customPrompt);
  assert.deepEqual(calls[3].input.concepts.map(concept => concept.topic), ["Circulation", "Circulation"]);

  const typed = await generateStudy(validateInput({ ...body, mcq: { ...mcq, count: 8, customPrompt } }), options);
  assert.equal(typed.coverage.requestedCount, 8);
  assert.equal(typed.draft.questions.length, 3);
});

test("large MCQ drafts keep every source concept and carry the full prompt", async () => {
  const concepts = Array.from({ length: 74 }, (_, index) => ({
    topic: "Anatomy", objective: "Distinct source concept " + (index + 1)
  }));
  const customPrompt = "Use concise stems. Explain each distractor. ".repeat(140).trim();
  const request = {
    task: "generate", mode: "mcq", input: "Source notes",
    mcq: { conceptCoverage: true, difficulty: "exam", customPrompt }
  };
  const options = {
    apiKey: "fixture-only", send(_url, providerRequest) {
      const body = JSON.parse(providerRequest.body);
      const input = JSON.parse(body.messages[0].content);
      assert.equal(input.customInstructions, customPrompt);
      const content = input.concepts
        ? { title: "Anatomy", questions: input.concepts.map(({ objective }, conceptIndex) => ({
            conceptIndex, stem: "How does " + objective + " work?", options: ["A", "B", "C", "D"], key: 0, explanation: "Source explanation."
          })) }
        : { title: "Anatomy", requestedCount: 0, concepts };
      return Response.json({ model: "claude-haiku-5-5", stop_reason: "end_turn",
        content: [{ type: "text", text: JSON.stringify(content) }] });
    }
  };
  const automatic = await generateStudy(validateInput(request), options);
  assert.equal(automatic.draft.questions.length, 74);
  const explicit = await generateStudy(validateInput({ ...request, mcq: { ...request.mcq, count: 72 } }), options);
  assert.deepEqual(explicit.coverage, { draftedCount: 72, requestedCount: 72 });
  assert.throws(() => validateInput({ ...request, mcq: { ...request.mcq, customPrompt: "x".repeat(16001) } }), { status: 400 });
});

test("each material mode sends optional instructions to Opus separately from the source", async () => {
  for (const mode of modes.filter(mode => mode !== "mcq")) {
    const response = await generateStudy(validateInput({ task: "generate", mode, input: "Source material",
      customInstructions: " Focus on the cardiovascular section. " }), {
      apiKey: "fixture-only", send(url, request) {
        const body = JSON.parse(request.body);
        assert.match(body.system, /Follow customInstructions/);
        assert.deepEqual(JSON.parse(body.messages[0].content), {
          sourceNotes: "Source material", customInstructions: "Focus on the cardiovascular section."
        });
        return providerFixture(url, request);
      }
    });
    assert.equal(response.appliedCustomInstructions, true);
    assert.ok(response.draft[generation(mode).key].length > 0);
  }
  assert.throws(() => validateInput({ task: "ask", input: "Source material", customInstructions: "Mix styles." }), { status: 400 });
});

test("Opus generates requested card types, uses every labelled region and carries the sibling masks", async () => {
  const qa = { kind: "qa", front: "Which chamber pumps to the lungs?", back: "Right ventricle", why: "Pulmonary circulation.",
    imageIndex: -1, region: null };
  const cloze = { ...qa, kind: "cloze", front: "The {{mitral valve}} separates the left atrium and ventricle.", back: "mitral valve" };
  const upper = { ...qa, kind: "occlusion", front: "What is the covered upper label?", back: "Aorta", imageIndex: 0,
    region: { x: 120, y: 100, w: 170, h: 70 } };
  const lower = { ...upper, front: "What is the covered lower label?", back: "Right ventricle",
    region: { x: 120, y: 310, w: 170, h: 70 } };
  const image = "/9j/AA==";
  const fake = (cards, multimodal) => ({ apiKey: "fixture", send: async (_url, request) => {
    const body = JSON.parse(request.body);
    assert.equal(body.model, model);
    if (multimodal) {
      assert.deepEqual(body.messages[0].content[2].source, { type: "base64", media_type: "image/jpeg", data: image });
    }
    return Response.json({ model, stop_reason: "end_turn",
      content: [{ type: "text", text: JSON.stringify({ title: "Heart anatomy", cards }) }] });
  } });
  const request = { task: "generate", mode: "anki", input: "Heart anatomy." };
  for (const card of [qa, cloze]) {
    const reply = await generateStudy(validateInput({ ...request, cardFormat: card.kind }), fake([card], false));
    assert.equal(reply.appliedCardFormat, card.kind);
    assert.equal(reply.draft.cards[0].kind, card.kind);
  }
  const images = [image];
  const mixed = await generateStudy(validateInput({ ...request, input: "", cardFormat: "mixed", images }), fake([qa, cloze, upper, lower], true));
  assert.deepEqual(mixed.draft.cards.map(card => card.kind), ["qa", "cloze", "occlusion", "occlusion"]);
  assert.equal(mixed.draft.cards[1].front, "The ____ separates the left atrium and ventricle.");
  assert.deepEqual(mixed.draft.cards[2].otherRegions, [lower.region]);
  assert.deepEqual(mixed.draft.cards[3].otherRegions, [upper.region]);
  assert.throws(() => validateInput({ ...request, cardFormat: "occlusion" }), { status: 400 });
  await assert.rejects(generateStudy(validateInput({ ...request, cardFormat: "occlusion", images }),
    fake([upper, { ...lower, region: upper.region }], true)), { status: 502 });
});

test("image-based cases preserve clinical priority and reject an unsafe rubric", async () => {
  const request = validateInput({ task: "generate", mode: "cases", input: "", images: ["/9j/AA=="], prioritizedCases: true });
  const valid = await generateStudy(request, { apiKey: "fixture", send: async (url, fetchRequest) => {
    const body = JSON.parse(fetchRequest.body);
    assert.ok(body.system.includes("build a related fictional case"));
    assert.equal(body.messages[0].content[2].type, "image");
    return providerFixture(url, fetchRequest);
  } });
  assert.equal(valid.appliedClinicalPriority, true);
  assert.equal(valid.draft.patients[0].priority.deadline, 0);
  for (const priority of [
    { firstAction: 0, deadline: 0, fatalSteps: [1] },
    { firstAction: 0, deadline: 2, fatalSteps: [0] },
    { firstAction: 0, deadline: 1, fatalSteps: [1] },
    { firstAction: 12, deadline: 8, fatalSteps: [1] }
  ]) {
    await assert.rejects(generateStudy(request, { apiKey: "fixture", send: async (url, fetchRequest) => {
      const response = await providerFixture(url, fetchRequest).json();
      const draft = JSON.parse(response.content[0].text);
      Object.assign(draft.patients[0].priority, priority);
      response.content[0].text = JSON.stringify(draft);
      return Response.json(response);
    } }), { status: 502 });
  }
});

test("selected exam format reaches both concept generation stages alongside custom instructions", async () => {
  const examContext = {
    id: "plab1", name: "PLAB 1", conventions: "SI units and UK terminology", leadIns: "Most likely diagnosis",
    choiceCount: 5, minimumStemWords: 35, maximumStemWords: 120
  };
  const request = {
    task: "generate", mode: "mcq", input: "The right ventricle pumps blood to the lungs.", examContext,
    mcq: { conceptCoverage: true, difficulty: "exam", customPrompt: "Only assess the right ventricle." }
  };
  const inputs = [];
  const result = await generateStudy(validateInput(request), { apiKey: "fixture-only", send(_url, req) {
    const body = JSON.parse(req.body);
    const received = JSON.parse(body.messages[0].content);
    inputs.push(received);
    assert.equal(received.customInstructions, request.mcq.customPrompt);
    assert.deepEqual(received.examContext, examContext);
    const results = received.concepts ? {
      title: "The right ventricle", questions: [{ stem: "Which chamber sends blood to the lungs?",
        options: ["Right ventricle", "Left ventricle", "Left atrium", "Right atrium", "Aorta"],
        key: 0, explanation: "The right ventricle provides pulmonary outflow.", conceptIndex: 0 }]
    } : { title: "The right ventricle", requestedCount: 0, concepts: [{ topic: "Heart", objective: "Right ventricular outflow" }] };
    return Response.json({ model, stop_reason: "end_turn", content: [{ type: "text", text: JSON.stringify(results) }] });
  } });
  assert.equal(inputs.length, 2);
  assert.equal(result.appliedExamContext, examContext.id);
  assert.equal(result.draft.questions[0].options.length, 5);
  assert.throws(() => validateInput({ ...request, examContext: { ...examContext, choiceCount: 6 } }), { status: 400 });
});
