// Free-tier cloud provider chain for Stethoscore:
//   1. Google Gemini Developer API (multimodal + native JSON schema)
//   2. Cloudflare Workers AI (10,000 free Neurons/day; cross-family fallback & reviewer)
//
// Providers are tried in priority order with automatic fallback on 429/404/5xx
// or malformed responses. During post-generation review, providers from a
// different model family than the writer are prioritized first.

import { StudyError } from "./opus.mjs";
import { familyOf } from "./verification/accuracy-model.js";

export const DEFAULT_FREE_MODELS = Object.freeze({
  gemini: ["gemini-4-hydrogen", "gemini-3.8-flash", "gemini-3.6-flash", "gemini-3-flash-preview"],
  workersAI: ["@cf/nvidia/nemotron-3-120b-a12b", "@cf/mistralai/mistral-small-3.1-24b-instruct"]
});

const GEMINI_BASE = "https://generativelanguage.googleapis.com/v1beta/models";
const CLOUDFLARE_BASE = "https://api.cloudflare.com/client/v4/accounts";

function parseModelList(value, fallback) {
  if (Array.isArray(value)) {
    const cleaned = value.map(item => String(item ?? "").trim()).filter(Boolean);
    return cleaned.length ? cleaned : fallback;
  }
  if (typeof value === "string" && value.trim()) {
    const cleaned = value.split(",").map(item => item.trim()).filter(Boolean);
    if (cleaned.length) return cleaned;
  }
  return fallback;
}

export function freeConfigFromEnv(env = process.env) {
  return {
    geminiApiKey: env.GEMINI_API_KEY?.trim() || "",
    geminiModels: parseModelList(env.GEMINI_FREE_MODELS, DEFAULT_FREE_MODELS.gemini),
    cloudflareAccountId: env.CLOUDFLARE_ACCOUNT_ID?.trim() || "",
    cloudflareApiToken: env.CLOUDFLARE_API_TOKEN?.trim() || "",
    cloudflareModels: parseModelList(env.CLOUDFLARE_FREE_MODELS, DEFAULT_FREE_MODELS.workersAI)
  };
}

export function configuredFreeProviders(config) {
  if (!config) return [];
  const entries = [];
  if (config.geminiApiKey?.trim()) {
    const models = parseModelList(config.geminiModels, DEFAULT_FREE_MODELS.gemini);
    for (const model of models) {
      entries.push({
        kind: "gemini",
        model,
        family: familyOf(model),
        supportsVision: true,
        apiKey: config.geminiApiKey.trim()
      });
    }
  }
  if (config.cloudflareAccountId?.trim() && config.cloudflareApiToken?.trim()) {
    const models = parseModelList(config.cloudflareModels, DEFAULT_FREE_MODELS.workersAI);
    for (const model of models) {
      entries.push({
        kind: "workers-ai",
        model,
        family: familyOf(model),
        supportsVision: false,
        accountId: config.cloudflareAccountId.trim(),
        apiToken: config.cloudflareApiToken.trim()
      });
    }
  }
  return entries;
}

export function hasImages(input) {
  return Array.isArray(input) && input.some(block => block?.type === "image");
}

function inputAsText(input) {
  if (typeof input === "string") return input;
  if (!Array.isArray(input)) return String(input ?? "");
  return input.filter(block => block?.type === "text" && typeof block.text === "string").map(block => block.text).join("\n");
}

function geminiParts(input) {
  if (typeof input === "string") return [{ text: input }];
  if (!Array.isArray(input)) return [{ text: String(input ?? "") }];
  return input.flatMap(block => {
    if (block?.type === "text" && typeof block.text === "string") return [{ text: block.text }];
    if (block?.type === "image" && block.source?.data) {
      return [{ inline_data: { mime_type: block.source.media_type || "image/jpeg", data: block.source.data } }];
    }
    return [];
  });
}

function parseJsonPayload(raw) {
  if (raw && typeof raw === "object" && !Array.isArray(raw)) return raw;
  if (typeof raw !== "string") return null;
  const trimmed = raw.trim();
  const unfenced = trimmed.startsWith("```")
    ? trimmed.replace(/^```(?:json)?\s*/i, "").replace(/\s*```$/, "").trim()
    : trimmed;
  try {
    const parsed = JSON.parse(unfenced);
    return parsed && typeof parsed === "object" && !Array.isArray(parsed) ? parsed : null;
  } catch {
    return null;
  }
}

async function callGemini(entry, { system, input, schema, maxTokens }, { send, signal }) {
  const url = `${GEMINI_BASE}/${encodeURIComponent(entry.model)}:generateContent`;
  const response = await send(url, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      "x-goog-api-key": entry.apiKey
    },
    signal,
    body: JSON.stringify({
      system_instruction: { parts: [{ text: system }] },
      contents: [{ role: "user", parts: geminiParts(input) }],
      generationConfig: {
        responseMimeType: "application/json",
        responseJsonSchema: schema,
        maxOutputTokens: maxTokens
      }
    })
  });
  if (!response.ok) return { ok: false, status: response.status };
  const body = await response.json();
  if (body.promptFeedback?.blockReason) return { ok: false, refusal: true };
  const candidate = body.candidates?.[0];
  if (!candidate) return { ok: false, status: 502 };
  if (["SAFETY", "RECITATION", "PROHIBITED_CONTENT"].includes(candidate.finishReason)) {
    return { ok: false, refusal: true };
  }
  const text = (candidate.content?.parts ?? [])
    .filter(part => typeof part?.text === "string" && !part.thought)
    .map(part => part.text)
    .join("");
  const data = parseJsonPayload(text);
  if (!data) return { ok: false, status: 502 };
  return { ok: true, data, model: body.modelVersion || entry.model, provider: "gemini" };
}

async function callWorkersAI(entry, { system, input, schema, maxTokens }, { send, signal }) {
  const url = `${CLOUDFLARE_BASE}/${encodeURIComponent(entry.accountId)}/ai/run/${entry.model}`;
  const headers = {
    "content-type": "application/json",
    authorization: `Bearer ${entry.apiToken}`
  };
  const userContent = inputAsText(input);
  const sendFormat = async (useSchema) => send(url, {
    method: "POST",
    headers,
    signal,
    body: JSON.stringify({
      max_tokens: maxTokens,
      messages: [
        {
          role: "system",
          content: useSchema
            ? system
            : `${system} Return strictly valid JSON matching this JSON Schema: ${JSON.stringify(schema)}`
        },
        { role: "user", content: userContent }
      ],
      response_format: useSchema
        ? { type: "json_schema", json_schema: schema }
        : { type: "json_object" }
    })
  });

  let response = await sendFormat(true);
  if (response.status === 400) {
    response = await sendFormat(false);
  }
  if (!response.ok) return { ok: false, status: response.status };
  const body = await response.json();
  if (body.success === false) return { ok: false, status: 502 };
  const choice = body.result?.choices?.[0] ?? body.choices?.[0];
  if (choice?.finish_reason === "content_filter" || choice?.message?.refusal) {
    return { ok: false, refusal: true };
  }
  const raw = body.result?.response !== undefined
    ? body.result.response
    : choice?.message?.content;
  const data = parseJsonPayload(raw);
  if (!data) return { ok: false, status: 502 };
  return { ok: true, data, model: entry.model, provider: "workers-ai" };
}

async function runChain(entries, request, { send = fetch, signal }) {
  let sawRateLimit = false;
  let sawAuthError = false;
  for (const entry of entries) {
    if (signal?.aborted) {
      const error = new Error("Request aborted");
      error.name = "AbortError";
      throw error;
    }
    let outcome;
    try {
      outcome = entry.kind === "gemini"
        ? await callGemini(entry, request, { send, signal })
        : await callWorkersAI(entry, request, { send, signal });
    } catch (error) {
      if (error instanceof StudyError || signal?.aborted || error?.name === "AbortError") throw error;
      continue;
    }
    if (outcome.ok) return outcome;
    if (outcome.refusal) throw new StudyError(422, "Try rephrasing this as an exam study question.");
    if (outcome.status === 429 || outcome.status === 529) sawRateLimit = true;
    if (outcome.status === 401 || outcome.status === 403) sawAuthError = true;
  }
  if (sawRateLimit) {
    throw new StudyError(429, "Today's free AI allowance is busy. Try again shortly.");
  }
  if (sawAuthError) {
    throw new StudyError(503, "The free AI providers could not authenticate. Check your free-tier API keys.");
  }
  throw new StudyError(502, "The free AI tier could not finish the request. Try again.");
}

export async function freeGenerate(request, options = {}) {
  const all = configuredFreeProviders(options.freeProviders);
  if (!all.length) {
    throw new StudyError(503, "The free AI tier is not configured on this server.");
  }
  const multimodal = hasImages(request.input);
  const eligible = multimodal ? all.filter(entry => entry.supportsVision) : all;
  if (!eligible.length) {
    throw new StudyError(503, "Image study tools on the free tier require a vision-capable provider such as Gemini.");
  }
  return runChain(eligible, request, options);
}

export async function freeReview(request, options = {}) {
  const all = configuredFreeProviders(options.freeProviders);
  if (!all.length) {
    throw new StudyError(503, "The free AI tier is not configured on this server.");
  }
  const writerFamily = request.writerModel ? familyOf(request.writerModel) : null;
  const crossFamily = writerFamily ? all.filter(entry => entry.family !== writerFamily) : all;
  const sameFamily = writerFamily ? all.filter(entry => entry.family === writerFamily) : [];
  const ordered = [...crossFamily, ...sameFamily];
  return runChain(ordered, request, options);
}
