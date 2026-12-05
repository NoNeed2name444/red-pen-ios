#!/usr/bin/env node
const value = process.argv[2] ?? process.env.STUDY_API_BASE_URL;
let origin;
try {
  const url = new URL(value);
  if (url.protocol !== "https:" || url.username || url.password || url.href !== url.origin + "/") {
    throw new Error();
  }
  origin = url.origin;
} catch {
  console.error("Pass the production HTTPS origin with no path, query or credentials.");
  process.exit(1);
}

async function expect(path, validate) {
  const response = await fetch(origin + path, { signal: AbortSignal.timeout(12_000), redirect: "error" });
  if (!response.ok) throw new Error(`${path} returned HTTP ${response.status}.`);
  if (!await validate(response)) throw new Error(`${path} is missing the expected production settings.`);
  console.log(`OK ${path}`);
}

async function expectDraftRoute() {
  const path = "/v1/generation-jobs/00000000-0000-0000-0000-000000000000";
  const response = await fetch(origin + path, { signal: AbortSignal.timeout(12_000), redirect: "error" });
  if (response.status !== 401 || (await response.json()).error !== "Missing draft access key.") {
    throw new Error("The generation job endpoint is missing or returned an unexpected response.");
  }
  console.log("OK generation job route");
}

try {
  await Promise.all([
    expectDraftRoute(),
    expect("/health", async response => {
      const status = await response.json();
      return status.configured === true && status.model === "gemini-3.5-flash-lite" &&
        status.generationModel === "gemini-3.5-flash-lite" &&
        status.orchestratorModel === "gemini-4-neon" &&
        status.reviewModel === "gemini-4-neon";
    }),
    expect("/v1/account/config", async response => {
      const config = await response.json();
      return config.signInWithApple === true && config.pairing === true && config.support === true;
    }),
    ...["/privacy", "/support"].map(path => expect(path, async response =>
      response.headers.get("content-type")?.startsWith("text/html") && (await response.text()).includes('href="mailto:')))
  ]);
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
}
