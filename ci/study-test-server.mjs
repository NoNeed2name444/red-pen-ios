import assert from "node:assert/strict";
import { createStudyServer } from "../Server/server.mjs";

export function providerFixture(url, request) {
  assert.equal(url, "https://api.anthropic.com/v1/messages");
  assert.equal(request.headers["anthropic-version"], "2023-06-01");
  const body = JSON.parse(request.body);
  assert.equal(body.output_config.format.type, "json_schema");
  const fields = body.output_config.format.schema.properties;
  const expectedModel = fields.items ? "claude-opus-5-5" : "claude-haiku-5-5";
  assert.equal(body.model, expectedModel);
  let result;
  if (fields.hint) {
    result = { hint: "Think about the direction of flow as blood leaves the heart for the lungs." };
  } else if (fields.stem && fields.key) {
    result = { stem: "A diagram tracks deoxygenated blood as it leaves a lower chamber toward both lungs. Where did the blood begin this part of its journey?",
      options: ["Right ventricle", "Right atrium", "Left atrium", "Left ventricle", "Coronary sinus"], key: 0,
      explanation: "The right ventricle sends deoxygenated blood through the pulmonary valve towards the lungs." };
  } else if (fields.answered) {
    const { questionType, question, options } = JSON.parse(body.messages[0].content);
    assert.ok(question && questionType);
    if (questionType === "imageLabel") result = {
      answered: false, answer: "", correctIndex: -1, explanation: "The diagram is needed.",
      optionNotes: [], steps: [], keyPoints: []
    };
    else result = {
      answered: true, answer: "Right ventricle", correctIndex: options.length ? 0 : -1,
      explanation: "The right ventricle pumps blood into the pulmonary trunk through the pulmonary valve.",
      optionNotes: options.map((option, index) => index === 0 ? "Pumps into the pulmonary trunk." : "Does not pump into the pulmonary trunk."),
      steps: [], keyPoints: ["The pulmonary trunk carries blood toward the lungs."]
    };
  } else if (fields.duels) {
    result = { duels: [{ a: "Indirect inguinal hernia", b: "Direct inguinal hernia",
      bottomLine: "The inferior epigastric vessels distinguish the two.", features: [
        { text: "Lateral to the inferior epigastric vessels", side: "a", why: "Follows the deep inguinal ring." },
        { text: "Medial to the inferior epigastric vessels", side: "b", why: "Passes through the posterior wall." },
        { text: "May present as a groin lump", side: "both", why: "Both are inguinal hernias." }
      ] }] };
  } else if (fields.scripts) {
    result = { scripts: [{ disease: "Indirect inguinal hernia", who: "Often seen in young men.",
      timeCourse: "A groin lump may grow over months.", keyFeatures: ["Groin lump"], examSigns: ["Cough impulse"],
      decisiveTest: "The sac lies lateral to the inferior epigastric vessels.", firstLine: "",
      lookalikes: ["Direct inguinal hernia"] }] };
  } else if (fields.concepts) {
    const { customInstructions } = JSON.parse(body.messages[0].content);
    const concepts = [
      { topic: "Circulation", objective: "Right ventricle" },
      { topic: "Musculoskeletal anatomy", objective: "Tendon" },
      { topic: "Neuroanatomy", objective: "Optic nerve" },
      { topic: "Circulation", objective: "Pulmonary veins" },
      { topic: "Circulation", objective: "Aortic valve" }
    ];
    result = {
      title: "Anatomy from lecture notes",
      requestedCount: Number(customInstructions.match(/write (\d+) questions/i)?.[1] ?? 0),
      concepts: /only circulation/i.test(customInstructions) ? concepts.filter(concept => concept.topic === "Circulation") : concepts
    };
  } else if (fields.questions) {
    result = {
      title: "Anatomy from lecture notes",
      questions: [
        {
          stem: "Which chamber pumps into the pulmonary trunk?",
          options: ["Right ventricle", "Left atrium", "Left ventricle", "Right atrium"], key: 0,
          explanation: "Blood leaves the right ventricle through the pulmonary valve into the pulmonary trunk."
        },
        {
          stem: "Which tissue attaches a muscle to a bone?",
          options: ["Ligament", "Articular cartilage", "Tendon", "Periosteum"], key: 2,
          explanation: "A tendon transfers muscle force to bone."
        },
        {
          stem: "Which cranial nerve transmits visual signals?",
          options: ["Oculomotor", "Optic", "Trochlear", "Abducens"], key: 1,
          explanation: "The optic nerve is formed from retinal ganglion cell axons."
        }
      ]
    };
    if (fields.questions.items.properties.conceptIndex || body.system.includes("Write exactly 5 items.")) {
      result.questions.push({
        stem: "Which chamber receives blood returning from the lungs?",
        options: ["Right atrium", "Left atrium", "Right ventricle", "Left ventricle"], key: 1,
        explanation: "The pulmonary veins carry blood from the lungs to the left atrium."
      }, {
        stem: "Which valve opens as the left ventricle ejects blood into the aorta?",
        options: ["Pulmonary valve", "Mitral valve", "Tricuspid valve", "Aortic valve"], key: 3,
        explanation: "The aortic valve separates the left ventricle from the aorta."
      });
    }
    if (fields.questions.items.properties.conceptIndex) {
      const { concepts } = JSON.parse(body.messages[0].content);
      const objectives = ["Right ventricle", "Tendon", "Optic nerve", "Pulmonary veins", "Aortic valve"];
      result.questions = concepts.map(({ objective }, conceptIndex) => {
        const question = result.questions[objectives.indexOf(objective)];
        assert.ok(question);
        return { ...question, conceptIndex };
      });
    }
  }
  else if (fields.cards) result = {
    title: "Anatomy recall cards",
    cards: [
      { front: "Where do the pulmonary veins end?", back: "The left atrium.", why: "They return blood from the lungs." },
      { front: "What connects muscle to bone?", back: "A tendon.", why: "It transmits muscular force." },
      { front: "Which nerve carries visual signals?", back: "The optic nerve.", why: "It contains retinal ganglion cell axons." }
    ]
  };
  else if (fields.stations) result = {
    title: "Blood pressure station",
    stations: [{ title: "Measure resting blood pressure", steps: ["Explain the measurement.", "Support the arm at heart level.",
      "Select an appropriate cuff.", "Record the result and the arm used."] }]
  };
  else if (fields.lines) result = {
    title: "Pulmonary circuit audio",
    lines: ["The right ventricle pumps blood toward the lungs.", "Blood exits through the pulmonary valve.",
      "The pulmonary trunk divides into the pulmonary arteries.", "Blood returns through the pulmonary veins."]
  };
  else if (fields.patients) result = {
    title: "Postural symptoms",
    patients: [{
      title: "Light-headed on standing", presentation: "A fictional patient has postural light-headedness after vomiting.",
      observations: "Alert and comfortable on arrival.", differential: ["Volume depletion", "Positional vertigo"], correctDiagnosis: 0,
      nextSteps: ["Review hydration and oral intake", "Perform a positional manoeuvre"], correctStep: 0, budget: 15,
      teaching: "Postural symptoms after fluid loss suggest volume depletion.",
      actions: [
        { title: "Ask about intake", result: "Drinking less than usual.", minutes: 2, key: true, redFlag: false, mustNotMiss: false, lowYield: false },
        { title: "Ask about bleeding", result: "No bleeding reported.", minutes: 2, key: false, redFlag: true, mustNotMiss: true, lowYield: false },
        { title: "Check symptoms while standing", result: "The same light-headedness returns.", minutes: 3, key: true, redFlag: false, mustNotMiss: false, lowYield: false }
      ]
    }]
  };
  else if (fields.items) {
    const input = JSON.parse(body.messages[0].content);
    if (input.questions) {
      result = { items: input.questions.map(q => {
        const answer = /nerve/i.test(q.stem) ? "optic" : /returning/i.test(q.stem) ? "left atrium"
          : /ventricle ejects/i.test(q.stem) ? "aortic valve" : /chamber/i.test(q.stem) ? "right ventricle" : "tendon";
        return { i: q.i, choice: q.options.findIndex(option => option.trim().toLowerCase() === answer),
          reason: "Sample anatomy answer." };
      }) };
    } else {
      result = { items: input.items.map(item => ({ i: item.i, risk: 1, issues: [], evidence: "none", citations: [], highStakes: false })) };
    }
  }
  else result = {
    explanation: "The right ventricle pumps blood into the pulmonary trunk. It passes through the pulmonary valve. The left atrium receives blood returning from the lungs.",
    recallQuestion: "Which valve is between the right ventricle and the pulmonary trunk?",
    recallAnswer: "The pulmonary valve."
  };
  if (fields.steps) {
    result.steps = [
      "Find the chamber that sends blood away from the heart towards the lungs.",
      "The right ventricle ejects through the pulmonary valve into the pulmonary trunk."
    ];
    result.thinkingPrompt = body.system.includes("asking the learner to notice")
      ? "Which side of the heart sends blood to the lungs?" : "";
  }
  if (fields.cards?.items.properties.kind) {
    const type = body.system.match(/requested '([^']+)' format/)?.[1] ?? "qa";
    const typed = result.cards.map(card => ({ ...card, kind: "qa", imageIndex: -1, region: null }));
    const cloze = { kind: "cloze", front: "The {{optic nerve}} carries signals from the retina.", back: "optic nerve",
      why: "It originates from the retinal ganglion cells.", imageIndex: -1, region: null };
    const images = Array.isArray(body.messages[0].content);
    const diagram = { kind: "occlusion", front: "Which nerve is covered in the diagram?", back: "Optic nerve",
      why: "It carries information from the retina.", imageIndex: 0, region: { x: 100, y: 200, w: 280, h: 110 } };
    result.cards = type === "mixed" ? [typed[0], cloze, ...(images ? [diagram] : [])]
      : type === "cloze" ? [cloze] : type === "occlusion" ? [diagram] : typed;
  }
  if (fields.patients?.items.properties.priority) {
    result.patients[0].priority = { firstAction: 0, deadline: 0, fatalSteps: [], rationale: "Ask about fluid losses first." };
  }
  return Response.json({
    model: body.model, stop_reason: "end_turn", content: [{ type: "text", text: JSON.stringify(result) }]
  });
}

if (process.argv[1] && new URL(import.meta.url).pathname === process.argv[1]) {
  async function timedFixture(url, request) {
    if (request.body.includes("Motion queue fixture") && JSON.parse(request.body).output_config.format.schema.properties.cards)
      await new Promise(resolve => setTimeout(resolve, 12000));
    return providerFixture(url, request);
  }
  createStudyServer({ apiKey: "fixture-only", send: timedFixture }).listen(18764, "127.0.0.1");
}
