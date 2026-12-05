import assert from "node:assert/strict";
import { createStudyServer } from "../Server/server.mjs";

export function geminiJsonResponse(model, result) {
  return Response.json({
    modelVersion: model,
    candidates: [{ finishReason: "STOP", content: { parts: [{ text: JSON.stringify(result) }] } }]
  });
}

export function extractGeminiRequest(url, request) {
  const modelMatch = String(url).match(/\/models\/([^:]+):generateContent/);
  const model = modelMatch ? decodeURIComponent(modelMatch[1]) : "";
  const body = JSON.parse(request.body);
  const system = body.systemInstruction?.parts?.[0]?.text ?? "";
  const parts = body.contents?.[0]?.parts ?? [];
  const text = parts.filter(part => typeof part?.text === "string").map(part => part.text).join("\n");
  const hasImage = parts.some(part => Boolean(part?.inline_data));
  const schema = body.generationConfig?.responseJsonSchema;
  const fields = schema?.properties ?? {};
  const role = request.headers?.["x-stethoscore-role"] ?? "";
  return { model, body, system, parts, text, hasImage, schema, fields, role };
}

export function providerFixture(url, request) {
  const { model, system, text, hasImage, fields, role } = extractGeminiRequest(url, request);
  assert.match(String(url), /^https:\/\/generativelanguage\.googleapis\.com\/v1beta\/models\/[^:]+:generateContent$/);
  assert.ok(request.headers["x-goog-api-key"]);
  const isOrchestrator = role === "orchestrator" || Boolean(fields.concepts || fields.targets || fields.cases || (fields.stations && fields.stations.items?.properties?.focus));
  const isReviewer = role === "reviewer" || Boolean(fields.items);
  const expectedModel = (isOrchestrator || isReviewer) ? "gemini-4-neon" : "gemini-3.5-flash-lite";
  assert.equal(model, expectedModel);

  let result;
  if (fields.hint) {
    result = { hint: "Think about the direction of flow as blood leaves the heart for the lungs." };
  } else if (fields.stem && fields.key) {
    result = {
      stem: "A diagram tracks deoxygenated blood as it leaves a lower chamber toward both lungs. Where did the blood begin this part of its journey?",
      options: ["Right ventricle", "Right atrium", "Left atrium", "Left ventricle", "Coronary sinus"],
      key: 0,
      explanation: "The right ventricle sends deoxygenated blood through the pulmonary valve towards the lungs."
    };
  } else if (fields.answered) {
    const { questionType, question, options } = JSON.parse(text);
    assert.ok(question && questionType);
    if (questionType === "imageLabel") {
      result = {
        answered: false, answer: "", correctIndex: -1, explanation: "The diagram is needed.",
        optionNotes: [], steps: [], keyPoints: []
      };
    } else {
      result = {
        answered: true, answer: "Right ventricle", correctIndex: options.length ? 0 : -1,
        explanation: "The right ventricle pumps blood into the pulmonary trunk through the pulmonary valve.",
        optionNotes: options.map((option, index) => index === 0 ? "Pumps into the pulmonary trunk." : "Does not pump into the pulmonary trunk."),
        steps: [], keyPoints: ["The pulmonary trunk carries blood toward the lungs."]
      };
    }
  } else if (fields.duels) {
    result = {
      duels: [{
        a: "Indirect inguinal hernia", b: "Direct inguinal hernia",
        bottomLine: "The inferior epigastric vessels distinguish the two.",
        features: [
          { text: "Lateral to the inferior epigastric vessels", side: "a", why: "Follows the deep inguinal ring." },
          { text: "Medial to the inferior epigastric vessels", side: "b", why: "Passes through the posterior wall." },
          { text: "May present as a groin lump", side: "both", why: "Both are inguinal hernias." }
        ]
      }]
    };
  } else if (fields.scripts) {
    result = {
      scripts: [{
        disease: "Indirect inguinal hernia", who: "Often seen in young men.",
        timeCourse: "A groin lump may grow over months.", keyFeatures: ["Groin lump"], examSigns: ["Cough impulse"],
        decisiveTest: "The sac lies lateral to the inferior epigastric vessels.", firstLine: "",
        lookalikes: ["Direct inguinal hernia"]
      }]
    };
  } else if (fields.concepts) {
    const { customInstructions = "" } = JSON.parse(text);
    const concepts = [
      { topic: "Circulation", objective: "Right ventricle" },
      { topic: "Musculoskeletal anatomy", objective: "Tendon" },
      { topic: "Neuroanatomy", objective: "Optic nerve" },
      { topic: "Circulation", objective: "Pulmonary veins" },
      { topic: "Circulation", objective: "Aortic valve" }
    ];
    const requestedFromSystem = Number(system.match(/Target exactly (\d+)/i)?.[1] ?? 0);
    const requestedFromPrompt = Number(customInstructions.match(/write (\d+) questions/i)?.[1] ?? 0);
    const filtered = /only circulation/i.test(customInstructions)
      ? concepts.filter(concept => concept.topic === "Circulation")
      : concepts;
    result = {
      title: "Anatomy from lecture notes",
      requestedCount: requestedFromSystem || requestedFromPrompt,
      concepts: requestedFromSystem > 0 ? filtered.slice(0, requestedFromSystem) : filtered
    };
  } else if (fields.targets) {
    result = {
      title: "Anatomy recall cards",
      targets: [
        { topic: "Circulation", focus: "Pulmonary veins termination" },
        { topic: "Musculoskeletal", focus: "Tendon attachment" },
        { topic: "Neuroanatomy", focus: "Optic nerve visual pathway" }
      ]
    };
  } else if (fields.cases) {
    result = {
      title: "Postural symptoms",
      cases: [
        { title: "Light-headed on standing", focus: "Postural hypotension from volume depletion after vomiting." }
      ]
    };
  } else if (fields.stations && fields.stations.items?.properties?.focus) {
    result = {
      title: "Blood pressure station",
      stations: [
        { title: "Measure resting blood pressure", focus: "Structured resting blood pressure measurement checklist." }
      ]
    };
  } else if (fields.questions) {
    const catalog = [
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
      },
      {
        stem: "Which chamber receives blood returning from the lungs?",
        options: ["Right atrium", "Left atrium", "Right ventricle", "Left ventricle"], key: 1,
        explanation: "The pulmonary veins carry blood from the lungs to the left atrium."
      },
      {
        stem: "Which valve opens as the left ventricle ejects blood into the aorta?",
        options: ["Pulmonary valve", "Mitral valve", "Tricuspid valve", "Aortic valve"], key: 3,
        explanation: "The aortic valve separates the left ventricle from the aorta."
      }
    ];
    if (fields.questions.items.properties.conceptIndex) {
      const { concepts } = JSON.parse(text);
      const objectives = ["Right ventricle", "Tendon", "Optic nerve", "Pulmonary veins", "Aortic valve"];
      result = {
        title: "Anatomy from lecture notes",
        questions: concepts.map(({ objective }, conceptIndex) => {
          const idx = objectives.indexOf(objective);
          const question = idx >= 0
            ? catalog[idx]
            : {
                stem: `Which statement best describes ${objective}?`,
                options: ["Right ventricle", "Left atrium", "Tendon", "Optic nerve"],
                key: 0,
                explanation: `Grounded in lecture notes for ${objective}.`
              };
          return { ...question, conceptIndex };
        })
      };
    } else {
      const wantFive = system.includes("Write exactly 5 items.");
      result = {
        title: "Anatomy from lecture notes",
        questions: wantFive ? catalog : catalog.slice(0, 3)
      };
    }
  } else if (fields.cards) {
    const allCards = [
      { front: "Where do the pulmonary veins end?", back: "The left atrium.", why: "They return blood from the lungs." },
      { front: "What connects muscle to bone?", back: "A tendon.", why: "It transmits muscular force." },
      { front: "Which nerve carries visual signals?", back: "The optic nerve.", why: "It contains retinal ganglion cell axons." }
    ];
    let selectedCards = allCards;
    try {
      const parsed = JSON.parse(text);
      if (Array.isArray(parsed.targets) && parsed.targets.length) {
        selectedCards = parsed.targets.map((target, idx) => allCards[idx] ?? {
          front: `Explain ${target.focus}?`,
          back: target.topic,
          why: `Key concept for ${target.topic}.`
        });
      }
    } catch {}
    result = { title: "Anatomy recall cards", cards: selectedCards };
  } else if (fields.stations) {
    result = {
      title: "Blood pressure station",
      stations: [{
        title: "Measure resting blood pressure",
        steps: [
          "Explain the measurement.",
          "Support the arm at heart level.",
          "Select an appropriate cuff.",
          "Record the result and the arm used."
        ]
      }]
    };
  } else if (fields.lines) {
    result = {
      title: "Pulmonary circuit audio",
      lines: [
        "The right ventricle pumps blood toward the lungs.",
        "Blood exits through the pulmonary valve.",
        "The pulmonary trunk divides into the pulmonary arteries.",
        "Blood returns through the pulmonary veins."
      ]
    };
  } else if (fields.patients) {
    result = {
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
  } else if (fields.items) {
    const input = JSON.parse(text);
    if (input.questions) {
      result = {
        items: input.questions.map(q => {
          const answer = /nerve/i.test(q.stem) ? "optic" : /returning/i.test(q.stem) ? "left atrium"
            : /ventricle ejects/i.test(q.stem) ? "aortic valve" : /chamber/i.test(q.stem) ? "right ventricle" : "tendon";
          return {
            i: q.i,
            choice: q.options.findIndex(option => option.trim().toLowerCase() === answer),
            reason: "Sample anatomy answer."
          };
        })
      };
    } else {
      result = {
        items: input.items.map(item => ({
          i: item.i, risk: 1, issues: [], evidence: "none", citations: [], highStakes: false
        }))
      };
    }
  } else {
    result = {
      explanation: "The right ventricle pumps blood into the pulmonary trunk. It passes through the pulmonary valve. The left atrium receives blood returning from the lungs.",
      recallQuestion: "Which valve is between the right ventricle and the pulmonary trunk?",
      recallAnswer: "The pulmonary valve."
    };
  }

  if (fields.steps) {
    result.steps = [
      "Find the chamber that sends blood away from the heart towards the lungs.",
      "The right ventricle ejects through the pulmonary valve into the pulmonary trunk."
    ];
    result.thinkingPrompt = system.includes("asking the learner to notice")
      ? "Which side of the heart sends blood to the lungs?" : "";
  }
  if (fields.cards?.items.properties.kind) {
    const type = system.match(/requested '([^']+)' format/)?.[1] ?? "qa";
    const typed = result.cards.map(card => ({ ...card, kind: "qa", imageIndex: -1, region: null }));
    const cloze = {
      kind: "cloze", front: "The {{optic nerve}} carries signals from the retina.", back: "optic nerve",
      why: "It originates from the retinal ganglion cells.", imageIndex: -1, region: null
    };
    const diagram = {
      kind: "occlusion", front: "Which nerve is covered in the diagram?", back: "Optic nerve",
      why: "It carries information from the retina.", imageIndex: 0, region: { x: 100, y: 200, w: 280, h: 110 }
    };
    result.cards = type === "mixed" ? [typed[0], cloze, ...(hasImage ? [diagram] : [])]
      : type === "cloze" ? [cloze] : type === "occlusion" ? [diagram] : typed;
  }
  if (fields.patients?.items.properties.priority) {
    result.patients[0].priority = { firstAction: 0, deadline: 0, fatalSteps: [], rationale: "Ask about fluid losses first." };
  }
  return geminiJsonResponse(model, result);
}

if (process.argv[1] && new URL(import.meta.url).pathname === process.argv[1]) {
  async function timedFixture(url, request) {
    const { fields } = extractGeminiRequest(url, request);
    if (request.body.includes("Motion queue fixture") && fields.cards)
      await new Promise(resolve => setTimeout(resolve, 12000));
    return providerFixture(url, request);
  }
  createStudyServer({ apiKey: "fixture-only", send: timedFixture }).listen(18764, "127.0.0.1");
}
