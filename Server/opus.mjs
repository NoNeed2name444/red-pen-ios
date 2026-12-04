// Anthropic is called only here. The client selects a study activity, never a model.
export const generationModel = "claude-haiku-5-5";
export const reviewModel = "claude-opus-5-5";
export const model = generationModel;
const liveFallbackModels = {
  [generationModel]: "claude-haiku-4-5-20251001",
  [reviewModel]: "claude-opus-4-6"
};

export class StudyError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

async function callAnthropic(
  { defaultModel, label, envVar, legacyEnvVar, system, input, schema, maxTokens },
  { apiKey, send = fetch, live = send === fetch, signal }
) {
  if (!apiKey) throw new StudyError(503, "The study server is waiting for its AI connection.");
  const configured = live
    ? (process.env[envVar]?.trim() || (legacyEnvVar ? process.env[legacyEnvVar]?.trim() : ""))
    : "";
  const configuredUpstream = configured || defaultModel;
  const callUpstream = targetModel => send("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: { "content-type": "application/json", "x-api-key": apiKey, "anthropic-version": "2023-06-01" },
    signal,
    body: JSON.stringify({
      model: targetModel, max_tokens: maxTokens,
      system,
      messages: [{ role: "user", content: input }],
      output_config: { format: { type: "json_schema", schema } }
    })
  });
  let requestedModel = configuredUpstream;
  let response = await callUpstream(requestedModel);
  if (response.status === 404 && live && requestedModel === defaultModel && liveFallbackModels[defaultModel]) {
    requestedModel = liveFallbackModels[defaultModel];
    response = await callUpstream(requestedModel);
  }
  if (!response.ok) {
    if (response.status === 429 || response.status === 529) throw new StudyError(429, "The assistant is busy. Try again shortly.");
    if ([401, 402, 403, 404].includes(response.status)) throw new StudyError(503, `The server could not access ${label}. Your study material is still here.`);
    throw new StudyError(502, "The assistant could not finish the request. Try again.");
  }
  const message = await response.json();
  if (message.stop_reason === "refusal") throw new StudyError(422, "Try rephrasing this as an exam study question.");
  const escaped = requestedModel.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  const sameModel = message.model === requestedModel || new RegExp(`^${escaped}-\\d{8}$`).test(message.model);
  if (!sameModel || message.stop_reason !== "end_turn" || !Array.isArray(message.content)) {
    throw new StudyError(502, "The assistant returned an incomplete response. Try a shorter prompt.");
  }
  let result;
  try {
    result = JSON.parse(message.content.filter(block => block.type === "text").map(block => block.text).join(""));
  } catch {
    throw new StudyError(502, "The assistant returned an unreadable response. Try again.");
  }
  return result;
}

export function haiku(request, options) {
  return callAnthropic({
    ...request,
    defaultModel: generationModel,
    label: "Claude Haiku 5.5",
    envVar: "ANTHROPIC_GENERATION_MODEL"
  }, options);
}

export function opus(request, options) {
  return callAnthropic({
    ...request,
    defaultModel: reviewModel,
    label: "Claude Opus 5.5",
    envVar: "ANTHROPIC_REVIEW_MODEL",
    legacyEnvVar: "ANTHROPIC_UPSTREAM_MODEL"
  }, options);
}
