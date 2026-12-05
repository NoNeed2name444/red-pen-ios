// Paid-tier Gemini 4 Neon + Parallel Gemini 3.5 Flash-Lite engine for Stethoscore:
//   - Orchestrator: gemini-4-neon (fast low-thinking planning into non-overlapping shards)
//   - Parallel Workers: gemini-3.5-flash-lite (the model directly under gemini-4-hydrogen,
//     run across parallel instances for fast, precise structured JSON generation)
//   - Reviewer: gemini-4-neon (fast, rigorous post-generation medical audit & blind solve)

import { StudyError } from "./opus.mjs";

export const orchestratorModel = "gemini-4-neon";
export const workerModel = "gemini-3.5-flash-lite";
export const reviewModel = "gemini-4-neon";
export const DEFAULT_PAID_PARALLELISM = 12;
export const MAX_PAID_PARALLELISM = 25;

const GEMINI_BASE = "https://generativelanguage.googleapis.com/v1beta/models";
const FIREBASE_BASE = "https://firebasevertexai.googleapis.com/v1beta/projects";
const APPCHECK_BASE = "https://firebaseappcheck.googleapis.com/v1/projects";

let appCheckCache = { key: "", token: "", until: 0 };

function clampParallelism(value, fallback = DEFAULT_PAID_PARALLELISM) {
  const parsed = Number.parseInt(String(value ?? ""), 10);
  if (!Number.isInteger(parsed) || parsed < 1) return fallback;
  return Math.min(MAX_PAID_PARALLELISM, parsed);
}

function normalizeThinkingLevel(value, allowed, fallback) {
  const level = String(value ?? "").trim().toLowerCase();
  return allowed.includes(level) ? level : fallback;
}

export function paidGeminiConfigFromEnv(env = process.env) {
  const apiKey = env.PAID_GEMINI_API_KEY?.trim() || env.GEMINI_API_KEY?.trim() || "";
  const firebaseApiKey = env.PAID_FIREBASE_API_KEY?.trim() || env.FIREBASE_API_KEY?.trim() || "";
  const firebaseProjectId = env.PAID_FIREBASE_PROJECT_ID?.trim() || env.FIREBASE_PROJECT_ID?.trim() || "";
  const firebaseAppId = env.PAID_FIREBASE_APP_ID?.trim() || env.FIREBASE_APP_ID?.trim() || "";
  const appCheckDebugToken = env.PAID_APPCHECK_DEBUG_TOKEN?.trim() || env.APPCHECK_DEBUG_TOKEN?.trim() || "";
  return {
    apiKey,
    firebaseApiKey,
    firebaseProjectId,
    firebaseAppId,
    appCheckDebugToken,
    orchestratorModel: env.PAID_ORCHESTRATOR_MODEL?.trim() || orchestratorModel,
    workerModel: env.PAID_WORKER_MODEL?.trim() || workerModel,
    reviewModel: env.PAID_REVIEW_MODEL?.trim() || reviewModel,
    parallelWorkers: clampParallelism(env.PAID_PARALLEL_WORKERS, DEFAULT_PAID_PARALLELISM),
    orchestratorThinking: normalizeThinkingLevel(env.NEON_ORCHESTRATOR_THINKING, ["low", "medium", "high", "xhigh"], "medium"),
    workerThinking: normalizeThinkingLevel(env.PAID_WORKER_THINKING, ["minimal", "low", "medium", "high"], "low"),
    reviewThinking: normalizeThinkingLevel(env.NEON_REVIEW_THINKING, ["low", "medium", "high", "xhigh"], "high")
  };
}

export function resolvePaidGeminiConfig(options = {}) {
  const base = options?.paidGemini && typeof options.paidGemini === "object" ? options.paidGemini : {};
  const fallbackKey = typeof options?.apiKey === "string" ? options.apiKey.trim() : "";
  const apiKey = base.apiKey?.trim() || fallbackKey;
  const firebaseApiKey = base.firebaseApiKey?.trim() || "";
  const firebaseProjectId = base.firebaseProjectId?.trim() || "";
  return {
    apiKey,
    firebaseApiKey,
    firebaseProjectId,
    firebaseAppId: base.firebaseAppId?.trim() || "",
    appCheckDebugToken: base.appCheckDebugToken?.trim() || "",
    orchestratorModel: base.orchestratorModel?.trim() || orchestratorModel,
    workerModel: base.workerModel?.trim() || workerModel,
    reviewModel: base.reviewModel?.trim() || reviewModel,
    parallelWorkers: clampParallelism(base.parallelWorkers ?? options?.parallelWorkers, DEFAULT_PAID_PARALLELISM),
    orchestratorThinking: normalizeThinkingLevel(base.orchestratorThinking, ["low", "medium", "high", "xhigh"], "medium"),
    workerThinking: normalizeThinkingLevel(base.workerThinking, ["minimal", "low", "medium", "high"], "low"),
    reviewThinking: normalizeThinkingLevel(base.reviewThinking, ["low", "medium", "high", "xhigh"], "high")
  };
}

export function isPaidGeminiConfigured(options = {}) {
  const config = resolvePaidGeminiConfig(options);
  return Boolean(config.apiKey || (config.firebaseApiKey && config.firebaseProjectId));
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

function parseJsonObject(raw) {
  if (raw && typeof raw === "object" && !Array.isArray(raw)) return raw;
  if (typeof raw !== "string") return null;
  let cleaned = raw.trim();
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

async function resolveAppCheckToken(config, { send, signal }) {
  if (!config.appCheckDebugToken || !config.firebaseAppId || !config.firebaseApiKey) return "";
  const cacheKey = `${config.firebaseAppId}:${config.firebaseProjectId}`;
  if (appCheckCache.key === cacheKey && appCheckCache.token && appCheckCache.until > Date.now()) {
    return appCheckCache.token;
  }
  const project = config.firebaseAppId.split(":")[1] || config.firebaseProjectId;
  const url = `${APPCHECK_BASE}/${encodeURIComponent(project)}/apps/${encodeURIComponent(config.firebaseAppId)}:exchangeDebugToken`;
  const response = await send(url, {
    method: "POST",
    headers: { "content-type": "application/json", "x-goog-api-key": config.firebaseApiKey },
    signal,
    body: JSON.stringify({ debugToken: config.appCheckDebugToken })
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

async function callPaidGemini(
  { role, targetModel, label, thinkingLevel, system, input, schema, maxTokens },
  options = {}
) {
  const config = resolvePaidGeminiConfig(options);
  const useAIStudio = Boolean(config.apiKey);
  const useFirebase = !useAIStudio && Boolean(config.firebaseApiKey && config.firebaseProjectId);
  if (!useAIStudio && !useFirebase) {
    throw new StudyError(503, "The study server is waiting for its paid Gemini API connection.");
  }

  const send = options.send ?? fetch;
  const signal = options.signal;
  const apiKey = useAIStudio ? config.apiKey : config.firebaseApiKey;
  const url = useAIStudio
    ? `${GEMINI_BASE}/${encodeURIComponent(targetModel)}:generateContent`
    : `${FIREBASE_BASE}/${encodeURIComponent(config.firebaseProjectId)}/models/${encodeURIComponent(targetModel)}:generateContent`;
  const appCheck = useFirebase
    ? await resolveAppCheckToken(config, { send, signal }).catch(() => "")
    : "";
  const headers = {
    "content-type": "application/json",
    "x-goog-api-key": apiKey,
    "x-stethoscore-role": role,
    ...(appCheck ? { "x-firebase-appcheck": appCheck } : {})
  };
  const parts = geminiParts(input);
  const isGemini4 = /^gemini-4/i.test(targetModel);

  const buildBody = (useSchema) => {
    // Gemini 4 Neon rejects out-of-range temperature/topP/topK; omit sampling overrides
    // and rely on explicit thinkingLevel + responseJsonSchema for fast, precise outputs.
    const generationConfig = {
      responseMimeType: "application/json",
      maxOutputTokens: Math.min(65536, isGemini4 ? Math.max(maxTokens * 2, 4096) : Math.max(maxTokens, 2048)),
      ...(useSchema ? { responseJsonSchema: schema } : {})
    };
    if (thinkingLevel && (isGemini4 || /^gemini-3/i.test(targetModel))) {
      generationConfig.thinkingConfig = { thinkingLevel };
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
  if (!response.ok) {
    if (response.status === 429 || response.status === 529) {
      throw new StudyError(429, "The assistant is busy. Try again shortly.");
    }
    if ([401, 402, 403, 404].includes(response.status)) {
      throw new StudyError(503, `The server could not access ${label}. Your study material is still here.`);
    }
    throw new StudyError(502, "The assistant could not finish the request. Try again.");
  }

  const body = await response.json();
  if (body.promptFeedback?.blockReason) {
    throw new StudyError(422, "Try rephrasing this as an exam study question.");
  }
  const candidate = body.candidates?.[0];
  if (!candidate) {
    throw new StudyError(502, "The assistant returned an incomplete response. Try a shorter prompt.");
  }
  if (["SAFETY", "RECITATION", "PROHIBITED_CONTENT"].includes(candidate.finishReason)) {
    throw new StudyError(422, "Try rephrasing this as an exam study question.");
  }
  if (body.modelVersion && typeof body.modelVersion === "string") {
    const escaped = targetModel.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
    const sameModel = body.modelVersion === targetModel || new RegExp(`^${escaped}(?:[-.].+)?$`).test(body.modelVersion);
    if (!sameModel) {
      throw new StudyError(502, "The assistant returned an unexpected model response. Try again.");
    }
  }
  const text = (candidate.content?.parts ?? [])
    .filter(part => typeof part?.text === "string" && !part.thought)
    .map(part => part.text)
    .join("");
  const data = parseJsonObject(text);
  if (!data) {
    throw new StudyError(502, "The assistant returned an unreadable response. Try again.");
  }
  return { data, model: targetModel, provider: "gemini" };
}

export function neonOrchestrate(request, options = {}) {
  const config = resolvePaidGeminiConfig(options);
  return callPaidGemini({
    ...request,
    role: "orchestrator",
    targetModel: config.orchestratorModel,
    label: "Gemini 4 Neon orchestrator",
    thinkingLevel: config.orchestratorThinking
  }, options);
}

export function flashLiteGenerate(request, options = {}) {
  const config = resolvePaidGeminiConfig(options);
  return callPaidGemini({
    ...request,
    role: "worker",
    targetModel: config.workerModel,
    label: "Gemini 3.5 Flash-Lite",
    thinkingLevel: config.workerThinking
  }, options);
}

export function neonReview(request, options = {}) {
  const config = resolvePaidGeminiConfig(options);
  return callPaidGemini({
    ...request,
    role: "reviewer",
    targetModel: config.reviewModel,
    label: "Gemini 4 Neon reviewer",
    thinkingLevel: config.reviewThinking
  }, options);
}

export async function runParallelWorkers(tasks, workerFn, concurrency = DEFAULT_PAID_PARALLELISM, signal) {
  if (!Array.isArray(tasks) || tasks.length === 0) return [];
  const limit = Math.max(1, Math.min(clampParallelism(concurrency), tasks.length));
  const results = new Array(tasks.length);
  let next = 0;

  async function runLane() {
    while (true) {
      signal?.throwIfAborted();
      const index = next++;
      if (index >= tasks.length) return;
      results[index] = await workerFn(tasks[index], index);
    }
  }

  await Promise.all(Array.from({ length: limit }, () => runLane()));
  return results;
}
