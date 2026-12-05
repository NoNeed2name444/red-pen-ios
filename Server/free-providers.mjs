// Free-tier & local provider chain for Stethoscore:
//   1. Local OpenAI-compatible server (LOCAL_LLM_BASE_URL) — e.g. MedGemma 2 via
//      Ollama (http://127.0.0.1:11434/v1), llama.cpp server, vLLM, or LM Studio
//   2. Google Gemini via AI Studio (GEMINI_API_KEY) or Firebase AI Logic
//      (FIREBASE_API_KEY + FIREBASE_PROJECT_ID, optional App Check) — multimodal + JSON
//   3. Cloudflare Workers AI (CLOUDFLARE_ACCOUNT_ID + CLOUDFLARE_API_TOKEN) —
//      10,000 free Neurons/day; cross-family fallback & reviewer
//
// Providers are tried in priority order with automatic fallback on 404/429/5xx,
// connection errors, or malformed responses. During post-generation review,
// providers from a different model family than the writer are prioritized first.

import { StudyError } from "./opus.mjs";
import { familyOf } from "./verification/accuracy-model.js";

export const DEFAULT_FREE_MODELS = Object.freeze({
  local: [
    "medgemma2",
    "google/medgemma-2-E4B-it",
    "google/medgemma-2-26B-A4B-it"
  ],
  gemini: [
    "gemini-4-hydrogen",
    "gemini-3.8-flash",
    "gemini-3.6-flash",
    "gemini-3.5-flash",
    "gemini-3.5-flash-lite",
    "gemini-3-flash-preview",
    "gemma-4-31b-it"
  ],
  workersAI: ["@cf/nvidia/nemotron-3-120b-a12b", "@cf/mistralai/mistral-small-3.1-24b-instruct"]
});

const GEMINI_BASE = "https://generativelanguage.googleapis.com/v1beta/models";
const FIREBASE_BASE = "https://firebasevertexai.googleapis.com/v1beta/projects";
const APPCHECK_BASE = "https://firebaseappcheck.googleapis.com/v1/projects";
const CLOUDFLARE_BASE = "https://api.cloudflare.com/client/v4/accounts";

let appCheckCache = { key: "", token: "", until: 0 };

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

function parseBoolean(value, fallback = true) {
  if (typeof value === "boolean") return value;
  if (typeof value === "string") {
    const normalized = value.trim().toLowerCase();
    if (["false", "0", "no", "off"].includes(normalized)) return false;
    if (["true", "1", "yes", "on"].includes(normalized)) return true;
  }
  return fallback;
}

export function localCompletionsUrl(baseUrl) {
  const trimmed = String(baseUrl ?? "").trim().replace(/\/+$/, "");
  if (!trimmed) return "";
  if (trimmed.endsWith("/chat/completions")) return trimmed;
  if (trimmed.endsWith("/v1")) return `${trimmed}/chat/completions`;
  return `${trimmed}/v1/chat/completions`;
}

export function freeConfigFromEnv(env = process.env) {
  return {
    localBaseUrl: env.LOCAL_LLM_BASE_URL?.trim() || "",
    localApiKey: env.LOCAL_LLM_API_KEY?.trim() || "",
    localModels: parseModelList(env.LOCAL_LLM_MODELS || env.LOCAL_LLM_MODEL, DEFAULT_FREE_MODELS.local),
    localVision: parseBoolean(env.LOCAL_LLM_VISION, true),
    localReasoningEffort: env.LOCAL_LLM_REASONING_EFFORT?.trim() ?? "none",
    geminiApiKey: env.GEMINI_API_KEY?.trim() || "",
    geminiModels: parseModelList(env.GEMINI_FREE_MODELS, DEFAULT_FREE_MODELS.gemini),
    firebaseApiKey: env.FIREBASE_API_KEY?.trim() || "",
    firebaseProjectId: env.FIREBASE_PROJECT_ID?.trim() || "",
    firebaseAppId: env.FIREBASE_APP_ID?.trim() || "",
    appCheckDebugToken: env.APPCHECK_DEBUG_TOKEN?.trim() || "",
    firebaseModels: parseModelList(env.FIREBASE_FREE_MODELS || env.GEMINI_FREE_MODELS, DEFAULT_FREE_MODELS.gemini),
    cloudflareAccountId: env.CLOUDFLARE_ACCOUNT_ID?.trim() || "",
    cloudflareApiToken: env.CLOUDFLARE_API_TOKEN?.trim() || "",
    cloudflareModels: parseModelList(env.CLOUDFLARE_FREE_MODELS, DEFAULT_FREE_MODELS.workersAI)
  };
}

export function configuredFreeProviders(config) {
  if (!config) return [];
  const entries = [];
  if (config.localBaseUrl?.trim()) {
    const models = parseModelList(config.localModels || config.localModel, DEFAULT_FREE_MODELS.local);
    const supportsVision = parseBoolean(config.localVision, true);
    const baseUrl = config.localBaseUrl.trim().replace(/\/+$/, "");
    const apiKey = config.localApiKey?.trim() || "";
    const rawEffort = config.localReasoningEffort === undefined ? "none" : String(config.localReasoningEffort).trim().toLowerCase();
    const reasoningEffort = ["none", "low", "medium", "high"].includes(rawEffort) ? rawEffort : "";
    for (const model of models) {
      entries.push({
        kind: "local",
        transport: "openai-compatible",
        model,
        family: familyOf(model),
        supportsVision,
        baseUrl,
        apiKey,
        reasoningEffort
      });
    }
  }
  if (config.geminiApiKey?.trim()) {
    const models = parseModelList(config.geminiModels, DEFAULT_FREE_MODELS.gemini);
    for (const model of models) {
      entries.push({
        kind: "gemini",
        transport: "aistudio",
        model,
        family: familyOf(model),
        supportsVision: true,
        apiKey: config.geminiApiKey.trim()
      });
    }
  }
  if (config.firebaseApiKey?.trim() && config.firebaseProjectId?.trim()) {
    const models = parseModelList(config.firebaseModels || config.geminiModels, DEFAULT_FREE_MODELS.gemini);
    for (const model of models) {
      entries.push({
        kind: "gemini",
        transport: "firebase",
        model,
        family: familyOf(model),
        supportsVision: true,
        apiKey: config.firebaseApiKey.trim(),
        projectId: config.firebaseProjectId.trim(),
        appId: config.firebaseAppId?.trim() || "",
        appCheckDebugToken: config.appCheckDebugToken?.trim() || ""
      });
    }
  }
  if (config.cloudflareAccountId?.trim() && config.cloudflareApiToken?.trim()) {
    const models = parseModelList(config.cloudflareModels, DEFAULT_FREE_MODELS.workersAI);
    for (const model of models) {
      entries.push({
        kind: "workers-ai",
        transport: "cloudflare",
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

function openAIUserContent(input) {
  if (!hasImages(input)) return inputAsText(input);
  return input.flatMap(block => {
    if (block?.type === "text" && typeof block.text === "string") {
      return [{ type: "text", text: block.text }];
    }
    if (block?.type === "image" && block.source?.data) {
      const mime = block.source.media_type || "image/jpeg";
      return [{ type: "image_url", image_url: { url: `data:${mime};base64,${block.source.data}` } }];
    }
    return [];
  });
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
  let cleaned = raw
    .replace(/<(?:think|thought)>[\s\S]*?<\/(?:think|thought)>/gi, "")
    .replace(/<\|thought\|>[\s\S]*?<\|\/thought\|>/gi, "")
    .trim();
  if (cleaned.startsWith("```")) {
    cleaned = cleaned.replace(/^```(?:json)?\s*/i, "").replace(/\s*```$/, "").trim();
  }
  try {
    const parsed = JSON.parse(cleaned);
    return parsed && typeof parsed === "object" && !Array.isArray(parsed) ? parsed : null;
  } catch {
    const first = cleaned.indexOf("{");
    const last = cleaned.lastIndexOf("}");
    if (first >= 0 && last > first) {
      try {
        const parsed = JSON.parse(cleaned.slice(first, last + 1));
        return parsed && typeof parsed === "object" && !Array.isArray(parsed) ? parsed : null;
      } catch {
        return null;
      }
    }
    return null;
  }
}

async function resolveAppCheckToken(entry, { send, signal }) {
  if (!entry.appCheckDebugToken || !entry.appId || !entry.apiKey) return "";
  const cacheKey = `${entry.appId}:${entry.projectId}`;
  if (appCheckCache.key === cacheKey && appCheckCache.token && appCheckCache.until > Date.now()) {
    return appCheckCache.token;
  }
  const project = entry.appId.split(":")[1] || entry.projectId;
  const url = `${APPCHECK_BASE}/${encodeURIComponent(project)}/apps/${encodeURIComponent(entry.appId)}:exchangeDebugToken`;
  const response = await send(url, {
    method: "POST",
    headers: { "content-type": "application/json", "x-goog-api-key": entry.apiKey },
    signal,
    body: JSON.stringify({ debugToken: entry.appCheckDebugToken })
  });
  if (!response.ok) return "";
  const body = await response.json();
  const seconds = parseInt(String(body.ttl || "3600"), 10) || 3600;
  appCheckCache = {
    key: cacheKey,
    token: body.token || "",
    until: Date.now() + Math.max(60, seconds - 300) * 1000
  };
  return appCheckCache.token;
}

async function callGemini(entry, { system, input, schema, maxTokens }, { send, signal }) {
  const url = entry.transport === "firebase"
    ? `${FIREBASE_BASE}/${encodeURIComponent(entry.projectId)}/models/${encodeURIComponent(entry.model)}:generateContent`
    : `${GEMINI_BASE}/${encodeURIComponent(entry.model)}:generateContent`;
  const appCheck = entry.transport === "firebase"
    ? await resolveAppCheckToken(entry, { send, signal }).catch(() => "")
    : "";
  const headers = {
    "content-type": "application/json",
    "x-goog-api-key": entry.apiKey,
    ...(appCheck ? { "x-firebase-appcheck": appCheck } : {})
  };
  const parts = geminiParts(input);

  const buildBody = (useSchema) => {
    const generationConfig = {
      responseMimeType: "application/json",
      maxOutputTokens: /^gemini-3/.test(entry.model) ? Math.max(maxTokens * 2, 1024) : maxTokens,
      ...(useSchema ? { responseJsonSchema: schema } : {})
    };
    if (entry.model.startsWith("gemma")) {
      generationConfig.thinkingConfig = { thinkingLevel: "minimal" };
    } else if (/^gemini-3/.test(entry.model) && maxTokens <= 1000) {
      generationConfig.thinkingConfig = { thinkingLevel: "low" };
    }
    const instructionText = useSchema
      ? system
      : `${system} Return strictly valid JSON matching this JSON Schema: ${JSON.stringify(schema)}`;
    return {
      systemInstruction: { parts: [{ text: instructionText }] },
      contents: [{ role: "user", parts }],
      generationConfig
    };
  };

  let response = await send(url, { method: "POST", headers, signal, body: JSON.stringify(buildBody(true)) });
  if (response.status === 400) {
    response = await send(url, { method: "POST", headers, signal, body: JSON.stringify(buildBody(false)) });
  }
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

async function callLocalLLM(entry, { system, input, schema, maxTokens }, { send, signal }) {
  const url = localCompletionsUrl(entry.baseUrl);
  const headers = {
    "content-type": "application/json",
    ...(entry.apiKey ? { authorization: `Bearer ${entry.apiKey}` } : {})
  };
  const userContent = openAIUserContent(input);
  const sendMode = async (mode, includeEffort = true) => {
    const systemPrompt = mode === "json_schema"
      ? system
      : `${system} Return strictly valid JSON matching this JSON Schema: ${JSON.stringify(schema)}`;
    const payload = {
      model: entry.model,
      max_tokens: maxTokens,
      stream: false,
      ...(includeEffort && entry.reasoningEffort ? { reasoning_effort: entry.reasoningEffort } : {}),
      messages: [
        { role: "system", content: systemPrompt },
        { role: "user", content: userContent }
      ]
    };
    if (mode === "json_schema") {
      payload.response_format = {
        type: "json_schema",
        json_schema: { name: "stethoscore_response", strict: true, schema }
      };
    } else if (mode === "json_object") {
      payload.response_format = { type: "json_object" };
    }
    return send(url, { method: "POST", headers, signal, body: JSON.stringify(payload) });
  };

  let response = await sendMode("json_schema", true);
  if (response.status === 400 || response.status === 422) {
    response = await sendMode("json_object", true);
  }
  if (response.status === 400 || response.status === 422) {
    response = await sendMode("plain", false);
  }
  if (!response.ok) return { ok: false, status: response.status };
  const body = await response.json();
  const choice = body.choices?.[0];
  if (!choice) return { ok: false, status: 502 };
  if (choice.finish_reason === "content_filter" || choice.message?.refusal) {
    return { ok: false, refusal: true };
  }
  const content = choice.message?.content;
  const raw = Array.isArray(content)
    ? content.filter(part => part?.type === "text" && typeof part.text === "string").map(part => part.text).join("")
    : content;
  const data = parseJsonPayload(raw);
  if (!data) return { ok: false, status: 502 };
  return { ok: true, data, model: body.model || entry.model, provider: "local" };
}

async function runChain(entries, request, { send = fetch, signal }) {
  let sawRateLimit = false;
  let sawAuthError = false;
  let sawConnectionError = false;
  for (const entry of entries) {
    if (signal?.aborted) {
      const error = new Error("Request aborted");
      error.name = "AbortError";
      throw error;
    }
    let outcome;
    try {
      outcome = entry.kind === "local"
        ? await callLocalLLM(entry, request, { send, signal })
        : entry.kind === "gemini"
          ? await callGemini(entry, request, { send, signal })
          : await callWorkersAI(entry, request, { send, signal });
    } catch (error) {
      if (error instanceof StudyError || signal?.aborted || error?.name === "AbortError") throw error;
      sawConnectionError = true;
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
  if (sawConnectionError && entries.every(entry => entry.kind === "local")) {
    throw new StudyError(503, "Could not reach the local AI server (LOCAL_LLM_BASE_URL). Make sure Ollama or your local model server is running.");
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
    throw new StudyError(503, "Image study tools on the free tier require a vision-capable provider such as MedGemma 2 (local) or Gemini.");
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
