import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { checkItem, verifyItems, verificationKey } from "./verification/check.mjs";
import { ruleHits } from "./verification/accuracy-rules.js";
import { claimGate } from "./verification/claims.js";
import { createStudyServer } from "./server.mjs";
import { providerFixture } from "../ci/study-test-server.mjs";

test("preserves the upstream numerical, medical notation and distractor regressions", () => {
  const vectors = JSON.parse(readFileSync(new URL("./verification/rule-vectors.json", import.meta.url)));
  for (const vector of vectors) {
    const item = vector.mcq ? { kind: "mcq", ...vector.mcq } : { kind: "fact", text: vector.text };
    const hits = ruleHits(item);
    for (const finding of vector.has ?? []) {
      assert.ok(hits.some(hit => `${hit.rule}:${hit.severity}` === finding), JSON.stringify(item));
    }
    for (const excluded of vector.not ?? []) {
      assert.ok(!hits.some(hit => hit.rule === excluded || `${hit.rule}:${hit.severity}` === excluded), JSON.stringify(item));
    }
  }
  assert.ok(vectors.length > 50);
});

const question = checkItem({
  kind: "mcq", stem: "Which chamber pumps blood into the pulmonary trunk?",
  options: ["Right ventricle", "Left atrium"], key: 0, explanation: "The right ventricle supplies the pulmonary circuit.",
  source: "The right ventricle pumps blood into the pulmonary trunk."
});

test("blinds the Opus solve and keeps a same-family review below Verified", async () => {
  const [report] = await verifyItems([question], { apiKey: "only-a-fixture", send(url, request) {
    const body = JSON.parse(request.body);
    const input = JSON.parse(body.messages[0].content);
    if (input.questions) assert.deepEqual(input.questions, [{ i: 0, stem: question.stem, options: question.options }]);
    return providerFixture(url, request);
  } });
  assert.equal(report.grade, "check");
  assert.equal(report.risk, 1);
  assert.equal(report.fromLecture, true);
  assert.equal(report.complete, true);
  assert.deepEqual(report.modelReview, {
    provider: "claude-opus-5-5", independentFamilies: 1, requiredFamilies: 3, writerFamilyExcluded: false
  });
  assert.ok(report.layers.some(stage => stage.detail === "Agreed with the key"));
  assert.notEqual(verificationKey(question), verificationKey({ ...question, key: 1 }));
});

test("holds incomplete higher-risk checks even without a model response", async () => {
  const [report] = await verifyItems([{
    kind: "card", text: "The example dose is 100 mg daily."
  }], {});
  assert.equal(report.complete, false);
  assert.equal(report.holdDraft, true);
  assert.match(report.issues[0].detail, /could not be fully checked/);
});

test("holds a generated question when the blind solver disputes the key", async () => {
  const [report] = await verifyItems([{ ...question, key: 1 }], {
    apiKey: "fixture-only", writer: "claude-opus-5-5", send: providerFixture
  });
  assert.equal(report.holdDraft, true);
  assert.ok(report.issues.some(issue => issue.layer === "Blind answer"));
});

test("detects contradictions and keeps scans truthful when the model is unavailable", async () => {
  const replaced = { kind: "fact", text: "Insulin does not lower blood glucose.",
    source: "Insulin lowers blood glucose and raises intracellular potassium uptake." };
  assert.equal(claimGate(replaced).hard[0].code, "negation");
  const [flag, unknown] = await verifyItems([replaced, question], { apiKey: "fixture-only", send: () => Response.json({}, { status: 429 }) });
  assert.equal(flag.grade, "check");
  assert.equal(flag.holdDraft, true);
  assert.equal(unknown.grade, "unchecked");
  assert.equal(unknown.risk, null);
  assert.equal(unknown.complete, false);
  assert.equal(unknown.modelReview.independentFamilies, 0);
});

test("applies the original clinical proof, and keeps a single model family below Checked", async () => {
  const raw = {
    kind: "mcq", key: 0, options: ["Positive", "Negative"], explanation: "",
    stem: "A 34-year-old man with HIV attends clinic. His TB skin test, read 48 hours after placement, shows 6 mm of induration. What is the most appropriate interpretation of this result?"
  };
  const check = candidate => verifyItems([checkItem(candidate)], {
    apiKey: "fixture-only", send: providerFixture
  }).then(([result]) => result);
  const report = await check(raw);
  assert.equal(report.grade, "check");
  assert.match(report.layers.find(layer => layer.name === "Clinical-vignette proof").detail, /1 alternatives checked.*sign-off is pending/);
  assert.ok(report.quotes.some(quote => quote.url.startsWith("https://www.cdc.gov/")));
  const weak = await check({ ...raw, stem: raw.stem.replace("6 mm", "3 mm") });
  assert.equal(weak.quotes.length, 0);
  const stale = await check({ ...raw, vignette: { v: 1, item: "different-content", key: 0 } });
  assert.match(stale.layers.find(layer => layer.name === "Clinical-vignette proof").detail, /another version/);
});

test("the Opus high-stakes signal can add a verification requirement", async () => {
  const [report] = await verifyItems([{ kind: "fact", text: "The material lists a management sequence.", source: "" }], {
    apiKey: "fixture-only",
    send: () => Response.json({ model: "claude-opus-5-5", stop_reason: "end_turn", content: [
      { type: "text", text: JSON.stringify({ items: [{ i: 0, risk: 1, issues: [], evidence: "none", citations: [], highStakes: true }] }) }
    ] })
  });
  assert.match(report.layers.find(layer => layer.name === "High-stakes claim check").detail, /needs stronger evidence/);
  assert.equal(report.grade, "check");
});

test("official lookups use allowlisted terms and unavailable evidence does not pass proof", async () => {
  const paths = [];
  const [report] = await verifyItems([question], { evidenceFetch(address) {
    paths.push(String(address));
    return Promise.resolve(new Response("outage", { status: 503 }));
  } });
  assert.ok(paths.length > 0);
  assert.ok(paths.every(path => !path.includes("ventricle")));
  assert.equal(report.grade, "unchecked");
  assert.ok(report.layers.some(layer => layer.detail === "Literal support was not established"));
});

test("library checks batch up to four items and preserve the allowance for individual checks", async t => {
  let calls = 0;
  const server = createStudyServer({ apiKey: "fixture-only", dailyLimit: 8, send: (url, request) => {
    calls++;
    return providerFixture(url, request);
  } });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());
  const post = (route, body) => fetch("http://127.0.0.1:" + server.address().port + route, {
    method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body)
  });
  const batchRoute = "/v1/accuracy/batch";
  const card = { kind: "card", text: "Which tissue attaches muscle to bone?\nTendon." };
  assert.equal((await post(batchRoute, { items: Array(5).fill(question) })).status, 400);
  const response = await post(batchRoute, { items: [question, card, question] });
  assert.equal(response.status, 200);
  const { reports } = await response.json();
  assert.equal(reports.length, 3);
  assert.ok(reports.every(report => report.complete));
  assert.deepEqual(reports[0], reports[2]);
  assert.equal(calls, 2);
  assert.equal((await post(batchRoute, { items: [card] })).status, 429);
  const cached = await post("/v1/accuracy", question).then(res => res.json());
  assert.equal(cached.cacheHit, true);
  assert.equal(calls, 2);
  const manual = await post("/v1/accuracy", { ...card, text: "Which nerve carries visual signals?\nThe optic nerve." });
  assert.equal(manual.status, 200);
  assert.equal(calls, 3);
});

test("batch reviews share lookups without assigning unrelated references to an item", async () => {
  const items = [
    { kind: "fact", text: "Asthma affects the airways.", source: "" },
    { kind: "fact", text: "Migraine may present with a headache.", source: "" },
    { kind: "card", text: "Asthma is a respiratory condition.", source: "" }
  ];
  const paths = [];
  const reports = await verifyItems(items, {
    apiKey: "fixture-only",
    evidenceFetch(address) {
      const url = new URL(address);
      paths.push(url);
      const topic = url.searchParams.get("term");
      if (!topic) return Promise.resolve(Response.json({ resultList: { result: [] } }));
      return Promise.resolve(new Response(`<nlmSearchResult><document url="https://medlineplus.gov/${topic}.html"><content name="title">${topic}</content><content name="FullSummary">&lt;p&gt;Information on ${topic}.&lt;/p&gt;</content></document></nlmSearchResult>`));
    },
    send(url, request) {
      const input = JSON.parse(JSON.parse(request.body).messages[0].content);
      assert.deepEqual(input.items.map(item => item.evidence.map(ref => ref.title)), [["asthma"], ["migraine"], ["asthma"]]);
      return providerFixture(url, request);
    }
  });
  assert.equal(paths.length, 4);
  assert.deepEqual(reports.map(report => report.references.map(ref => ref.title)), [["asthma"], ["migraine"], ["asthma"]]);
});

test("withholds flagged generated questions and deduplicates repeated manual calls", async t => {
  let checkerCalls = 0;
  const send = async (url, request) => {
    const body = JSON.parse(request.body);
    const input = body.output_config.format.schema.properties.items && JSON.parse(body.messages[0].content);
    if (input) checkerCalls++;
    if (input?.items?.length === 3) return Response.json({
      model: "claude-opus-5-5", stop_reason: "end_turn", content: [{ type: "text", text: JSON.stringify({
        items: input.items.map(({i}) => ({ i, risk: i === 1 ? 4 : 1,
          issues: i === 1 ? ["The stated key conflicts with the study source."] : [], evidence: "none", citations: [], highStakes: false }))
      }) }]
    });
    return providerFixture(url, request);
  };
  const server = createStudyServer({ apiKey: "fixture-only", send });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());
  const post = (route, body) => fetch("http://127.0.0.1:" + server.address().port + route, {
    method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body)
  }).then(async r => [r.status, await r.json()]);
  const [status, generation] = await post("/v1/study", { task: "generate", mode: "mcq", input: question.source });
  assert.equal(status, 200);
  assert.equal(generation.draft.questions.length, 2);
  assert.equal(generation.held[0].position, 2);
  assert.equal(generation.verification.length, 2);
  assert.ok(generation.verification.every(report => report.layers.some(layer => layer.detail.includes("writer’s family is excluded"))));
  assert.ok(generation.verification.every(report => report.modelReview.writerFamilyExcluded &&
    report.modelReview.independentFamilies === 0 && report.modelReview.requiredFamilies === 3));
  const before = checkerCalls;
  const [a, b] = await Promise.all([post("/v1/accuracy", question), post("/v1/accuracy", question)]);
  assert.equal(a[0], 200);
  assert.equal(b[0], 200);
  const durableResult = ({ cacheHit, ...result }) => result;
  assert.deepEqual(durableResult(a[1]), durableResult(b[1]));
  assert.equal(checkerCalls - before, 2);
  const [, cached] = await post("/v1/accuracy", question);
  assert.equal(cached.cacheHit, true);
  assert.equal(checkerCalls - before, 2);
});
