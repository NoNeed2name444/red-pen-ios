import { GenerationJobs } from "./generation-jobs.mjs";
import { createHash, timingSafeEqual } from "node:crypto";
import { dirname, join } from "node:path";
import { coachQuestion, validateCoaching } from "./question-coaching.mjs";
import { generateClinicalStudy, validateClinicalStudy } from "./clinical-study.mjs";
import { createAccountHandler } from "./account.mjs";
import { releasePages } from "./release-pages.mjs";
import { validateVoice, generateVoice } from "./voice.mjs";
import { generation } from "./generation.mjs";
import { checkItem, draftItems, verificationKey, verifyItems } from "./verification/check.mjs";
import {
  configuredFreeProviders,
  freeConfigFromEnv,
  isPaidGeminiConfigured,
  orchestratorModel,
  paidGeminiConfigFromEnv,
  resolvePaidGeminiConfig
} from "./providers.mjs";
import http from "node:http";
import { pathToFileURL } from "node:url";
import {
  FREE_TIER_LIMITS,
  generateStudy,
  generationModel,
  model,
  reviewModel,
  StudyError,
  validateInput
} from "./study.mjs";

function reply(res, status, value) {
  if (res.destroyed) return;
  res.writeHead(status, {
    "content-type": "application/json; charset=utf-8",
    "cache-control": "no-store",
    "x-content-type-options": "nosniff",
    "x-frame-options": "DENY",
    "referrer-policy": "no-referrer",
    "cross-origin-resource-policy": "same-origin"
  });
  res.end(JSON.stringify(value));
}

async function readBody(req, limit) {
  if (!req.headers["content-type"]?.startsWith("application/json")) throw new StudyError(415, "Send JSON study material.");
  let bytes = 0;
  const chunks = [];
  for await (const chunk of req) {
    bytes += chunk.length;
    if (bytes > limit) throw new StudyError(413, "This excerpt is too large.");
    chunks.push(chunk);
  }
  try { return JSON.parse(Buffer.concat(chunks).toString("utf8")); }
  catch { throw new StudyError(400, "The study request could not be read."); }
}

function parseTokens(raw) {
  const list = Array.isArray(raw)
    ? raw
    : typeof raw === "string"
      ? raw.split(",")
      : [];
  return list
    .map(token => String(token ?? "").trim())
    .filter(Boolean)
    .map(token => createHash("sha256").update(token).digest());
}

function hasValidProToken(req, tokenDigests) {
  if (!tokenDigests.length) return true;
  const headerToken = typeof req.headers["x-study-pro-token"] === "string"
    ? req.headers["x-study-pro-token"].trim()
    : "";
  const authHeader = typeof req.headers.authorization === "string"
    ? req.headers.authorization.trim()
    : "";
  const bearer = authHeader.startsWith("Bearer ") ? authHeader.slice(7).trim() : "";
  const candidates = [headerToken, bearer].filter(Boolean);
  for (const candidate of candidates) {
    const digest = createHash("sha256").update(candidate).digest();
    if (tokenDigests.some(expected => timingSafeEqual(digest, expected))) return true;
  }
  return false;
}

function positiveInt(value, fallback) {
  const parsed = Number.parseInt(String(value ?? ""), 10);
  return Number.isInteger(parsed) && parsed >= 1 ? parsed : fallback;
}

function freeQuotaBucket(input) {
  if (input?.task === "quiz" || (input?.task === "generate" && input?.mode === "mcq")) return "questions";
  if (input?.task === "generate" && input?.mode === "anki") return "cards";
  if (input?.task === "generate" && input?.mode === "cases") return "cases";
  return null;
}

function generatedItemCount(input, result) {
  const bucket = freeQuotaBucket(input);
  if (bucket === "questions") return (result.draft?.questions ?? result.quiz?.questions ?? []).length;
  if (bucket === "cards") return (result.draft?.cards ?? []).length;
  if (bucket === "cases") return (result.draft?.patients ?? []).length;
  return 0;
}

export function createStudyServer({
  apiKey,
  paidGemini = null,
  freeProviders = null,
  dailyLimit = 500,
  freeDailyLimit = 40,
  freeGlobalDailyLimit = 1000,
  freeLimits = FREE_TIER_LIMITS,
  freeInstantMode = true,
  proAccessTokens = null,
  send = fetch,
  evidenceFetch,
  account,
  jobDirectory,
  jobKeyFile,
  supportEmail,
  verifyGenerated = true
}) {
  // An anonymous class can share this single-process service. Bound calls and concurrency
  // across all clients even if a client changes address. Set the provider's spend limit too.
  if (!Number.isInteger(dailyLimit) || dailyLimit < 1) throw new Error("DAILY_REQUEST_LIMIT must be a positive integer.");
  if (!Number.isInteger(freeDailyLimit) || freeDailyLimit < 1) throw new Error("FREE_DAILY_REQUEST_LIMIT must be a positive integer.");
  if (!Number.isInteger(freeGlobalDailyLimit) || freeGlobalDailyLimit < 1) throw new Error("FREE_GLOBAL_DAILY_LIMIT must be a positive integer.");
  const normalizedFreeLimits = Object.freeze({
    questions: positiveInt(freeLimits?.questions, FREE_TIER_LIMITS.questions),
    cards: positiveInt(freeLimits?.cards, FREE_TIER_LIMITS.cards),
    cases: positiveInt(freeLimits?.cases, FREE_TIER_LIMITS.cases)
  });
  const live = send === fetch;
  const paidConfig = resolvePaidGeminiConfig({ apiKey, paidGemini });
  const freeChain = configuredFreeProviders(freeProviders);
  const hasPaid = isPaidGeminiConfigured({ apiKey, paidGemini });
  const hasFree = freeChain.length > 0;
  const proTokens = parseTokens(proAccessTokens);
  const handleAccount = createAccountHandler(account);
  const handleReleasePages = releasePages(supportEmail);
  let scanning = false;
  let active = 0;
  const scanLimit = Math.min(20, Math.floor(dailyLimit / 4));
  const cache = new Map();
  const checking = new Map();
  const intake = new Map();
  const freeClientUsage = new Map();
  const freeItemUsage = new Map();

  function clientKey(req) {
    return req.socket?.remoteAddress ?? "unknown";
  }

  function currentFreeItems(address) {
    const day = new Date().toISOString().slice(0, 10);
    if (freeItemUsage.size >= 4096) {
      for (const [key, entry] of freeItemUsage) if (entry.day !== day) freeItemUsage.delete(key);
      if (!freeItemUsage.has(address) && freeItemUsage.size >= 4096) {
        freeItemUsage.delete(freeItemUsage.keys().next().value);
      }
    }
    const existing = freeItemUsage.get(address);
    if (existing?.day === day) return existing;
    const fresh = { day, questions: 0, cards: 0, cases: 0 };
    freeItemUsage.set(address, fresh);
    return fresh;
  }

  function remainingFreeItems(address, bucket) {
    if (!bucket) return undefined;
    const used = currentFreeItems(address)[bucket] ?? 0;
    return Math.max(0, normalizedFreeLimits[bucket] - used);
  }

  function recordFreeItems(address, bucket, delta) {
    if (!bucket || !Number.isInteger(delta) || delta <= 0) return;
    const entry = currentFreeItems(address);
    entry[bucket] = Math.min(normalizedFreeLimits[bucket], (entry[bucket] ?? 0) + delta);
  }

  function snapshotFreeQuota(address) {
    const used = currentFreeItems(address);
    return {
      questions: { used: used.questions, limit: normalizedFreeLimits.questions },
      cards: { used: used.cards, limit: normalizedFreeLimits.cards },
      cases: { used: used.cases, limit: normalizedFreeLimits.cases }
    };
  }

  function admit(req) {
    const now = Date.now();
    const minute = Math.floor(now / 60000);
    const address = clientKey(req);
    if (intake.size >= 2048) {
      for (const [key, window] of intake) if (window.minute !== minute) intake.delete(key);
      if (!intake.has(address) && intake.size >= 2048) intake.delete(intake.keys().next().value);
    }
    const current = intake.get(address);
    const count = current?.minute === minute ? current.count : 0;
    if (count >= 30) throw new StudyError(429, "Too many new requests. Try again shortly.");
    intake.set(address, { minute, count: count + 1 });
  }

  function resolveTier(req, bodyTier) {
    const rawHeader = typeof req.headers["x-study-tier"] === "string" ? req.headers["x-study-tier"].trim().toLowerCase() : "";
    const rawBody = typeof bodyTier === "string" ? bodyTier.trim().toLowerCase() : "";
    const requested = rawHeader || rawBody;
    if (requested && requested !== "free" && requested !== "paid") {
      throw new StudyError(400, "Choose either the free or paid study tier.");
    }
    if (proTokens.length > 0) {
      const entitled = hasValidProToken(req, proTokens);
      if (!entitled) {
        if (requested === "paid") {
          throw new StudyError(402, "An active Stethoscore Pro subscription is required for Gemini 4 Neon orchestrated parallel generation.");
        }
        return "free";
      }
    }
    if (requested === "free") return "free";
    if (requested === "paid") return "paid";
    if (hasPaid) return "paid";
    if (hasFree) return "free";
    return "paid";
  }

  function budgetedSend(url, request, scan = false) {
    if (scan && jobs.usage("library") >= scanLimit)
      throw new StudyError(429, "Today's library check allowance has been used.");
    if (jobs.usage("provider") >= dailyLimit)
      throw new StudyError(429, "Today's shared AI allowance has been used. Saved sets remain available.");
    jobs.countUsage("provider");
    if (scan) jobs.countUsage("library");
    return send(url, request);
  }

  function freeBudgetedSend(url, request, address) {
    const day = new Date().toISOString().slice(0, 10);
    if (jobs.usage("free") >= freeGlobalDailyLimit) {
      throw new StudyError(429, "Today's free AI allowance has been used. Try again tomorrow or switch to Pro.");
    }
    if (freeClientUsage.size >= 4096) {
      for (const [key, entry] of freeClientUsage) if (entry.day !== day) freeClientUsage.delete(key);
      if (!freeClientUsage.has(address) && freeClientUsage.size >= 4096) {
        freeClientUsage.delete(freeClientUsage.keys().next().value);
      }
    }
    const existing = freeClientUsage.get(address);
    const used = existing?.day === day ? existing.count : 0;
    if (used >= freeDailyLimit) {
      throw new StudyError(429, "Today's free AI allowance has been used for this device. Try again tomorrow or switch to Pro.");
    }
    freeClientUsage.set(address, { day, count: used + 1 });
    jobs.countUsage("free");
    return send(url, request);
  }

  function checkTogether(items, opts) {
    const tierTag = opts.tier === "free" ? "free:" : "paid:";
    const keys = items.map(item => tierTag + verificationKey(item));
    const cached = new Map();
    const pending = new Map();
    for (let i = 0; i < keys.length; i++) {
      const key = keys[i];
      const entry = cache.get(key);
      if (entry && entry.expires > Date.now()) cached.set(key, { ...entry.report, cacheHit: true });
      else if (!checking.has(key)) pending.set(key, items[i]);
    }
    // Shared work has its own timeout, so one student's dismissal cannot
    // cancel another student's check.
    if (pending.size) {
      const work = verifyItems([...pending.values()], { ...opts, signal: AbortSignal.timeout(90000) });
      for (const [i, key] of [...pending.keys()].entries()) {
        checking.set(key, work.then(reports => {
          const report = reports[i];
          if (report.complete) {
            if (cache.size >= 128) cache.delete(cache.keys().next().value);
            cache.set(key, { report, expires: Date.now() + 3600000 });
          }
          return report;
        }).finally(() => checking.delete(key)));
      }
    }
    return Promise.all(keys.map(key => cached.get(key) ?? checking.get(key)));
  }

  async function reviewGeneratedItems(items, writer, options, batchSize) {
    const runRemoteReview = verifyGenerated && !(options.tier === "free" && freeInstantMode);
    const reviewConcurrency = options.tier === "paid"
      ? Math.min(20, Math.max(paidConfig.parallelWorkers, Math.ceil(items.length / batchSize)))
      : 2;
    const reports = [];
    for (let start = 0; start < items.length; start += batchSize * reviewConcurrency) {
      options.signal.throwIfAborted();
      const groups = [];
      for (let offset = start; offset < Math.min(start + batchSize * reviewConcurrency, items.length); offset += batchSize) {
        const signal = AbortSignal.any([options.signal, AbortSignal.timeout(90000)]);
        groups.push(verifyItems(items.slice(offset, offset + batchSize), {
          ...options, signal, writer,
          ...(runRemoteReview ? {} : { apiKey: undefined, paidGemini: undefined, freeProviders: undefined, evidenceFetch: undefined })
        }));
      }
      reports.push(...(await Promise.all(groups)).flat());
    }
    return { reports, runRemoteReview };
  }

  async function verifiedStudy(input, options, checkingDraft) {
    const bucket = options.tier === "free" ? freeQuotaBucket(input) : null;
    const address = options.clientAddress ?? "default";
    const freeRemaining = bucket ? remainingFreeItems(address, bucket) : undefined;
    const result = await generateStudy(input, {
      ...options,
      freeLimits: normalizedFreeLimits,
      freeRemaining
    });

    if (bucket) {
      recordFreeItems(address, bucket, generatedItemCount(input, result));
      result.freeQuota = snapshotFreeQuota(address);
    }

    if (result.draft) {
      checkingDraft?.();
      const mode = generation(input.mode);
      const original = result.draft[mode.key];
      const items = draftItems(input.mode, result.draft, input.input);
      const batchSize = items.length >= 40 ? 20 : (input.mcq?.conceptCoverage || input.cardFormat ? 10 : Math.max(1, items.length));
      const { reports, runRemoteReview } = await reviewGeneratedItems(items, result.model, options, batchSize);
      result.held = reports.flatMap((report, i) => report.holdDraft ? [{ position: i + 1, report }] : []);
      result.verification = reports.filter(report => !report.holdDraft);
      result.draft[mode.key] = original.filter((_, i) => !reports[i].holdDraft);
      const reviewer = runRemoteReview ? reports.find(report => report.modelReview?.provider)?.modelReview.provider : null;
      result.reviewModel = reviewer ?? (options.tier === "free" ? null : paidConfig.reviewModel);
    } else if (result.quiz) {
      checkingDraft?.();
      const original = result.quiz.questions;
      const items = draftItems("mcq", result.quiz, input.input);
      const { reports, runRemoteReview } = await reviewGeneratedItems(items, result.model, options, Math.max(1, items.length));
      result.held = reports.flatMap((report, i) => report.holdDraft ? [{ position: i + 1, report }] : []);
      result.verification = reports.filter(report => !report.holdDraft);
      result.quiz.questions = original.filter((_, i) => !reports[i].holdDraft);
      const reviewer = runRemoteReview ? reports.find(report => report.modelReview?.provider)?.modelReview.provider : null;
      result.reviewModel = reviewer ?? (options.tier === "free" ? null : paidConfig.reviewModel);
    }
    return result;
  }

  const jobs = new GenerationJobs({
    directory: jobDirectory, keyFile: jobKeyFile, available: () => active < 4,
    async execute(jobInput, cancellation, checkingDraft) {
      active++;
      try {
        const tier = jobInput.tier === "free" ? "free" : "paid";
        const address = jobInput.clientAddress ?? "job";
        // A long source can require many writing and verification calls. Bound each
        // upstream call independently so healthy jobs can finish all their batches.
        function sendDraftCall(url, request) {
          const perCallMs = tier === "free" && freeChain.some(entry => entry.kind === "local") ? 300000 : 180000;
          const signal = AbortSignal.any([request.signal ?? cancellation, AbortSignal.timeout(perCallMs)]);
          return tier === "free"
            ? freeBudgetedSend(url, { ...request, signal }, address)
            : budgetedSend(url, { ...request, signal });
        }
        return await verifiedStudy(jobInput, {
          apiKey,
          paidGemini,
          freeProviders,
          freeInstantMode,
          clientAddress: address,
          tier,
          evidenceFetch,
          signal: cancellation,
          send: sendDraftCall,
          live
        }, checkingDraft);
      } finally { active--; }
    }
  });

  const server = http.createServer({ requestTimeout: 610000, headersTimeout: 10000 }, async (req, res) => {
    if (req.method === "GET" && req.url === "/health") {
      return reply(res, 200, {
        model: paidConfig.workerModel || model,
        generationModel: paidConfig.workerModel || generationModel,
        orchestratorModel: paidConfig.orchestratorModel || orchestratorModel,
        reviewModel: paidConfig.reviewModel || reviewModel,
        parallelWorkers: paidConfig.parallelWorkers,
        configured: hasPaid,
        freeTier: {
          configured: hasFree,
          instant: freeInstantMode,
          providers: [...new Set(freeChain.map(entry => entry.kind))],
          models: freeChain.map(entry => entry.model),
          limits: normalizedFreeLimits
        }
      });
    }
    if (handleReleasePages(req, res) || await handleAccount(req, res)) return;
    const job = /^\/v1\/generation-jobs\/([a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12})$/i.exec(req.url);
    if (job && ["PUT", "GET", "DELETE"].includes(req.method)) {
      try {
        let input;
        if (req.method === "PUT") {
          if (!/^Bearer [A-Fa-f0-9-]{36,80}$/.test(req.headers.authorization ?? "")) {
            throw new StudyError(401, "Missing draft access key.");
          }
          admit(req);
          const body = await readBody(req, 3100000);
          const tier = resolveTier(req, body?.tier);
          input = { ...validateInput(body), tier, clientAddress: clientKey(req) };
          if (input.task !== "generate") throw new StudyError(400, "Choose a study generation mode.");
          if (tier === "paid" && !hasPaid) throw new StudyError(503, "The study server is waiting for its AI connection.");
          if (tier === "free" && !hasFree) throw new StudyError(503, "The free AI tier is not configured on this server.");
          if (tier === "free") {
            const bucket = freeQuotaBucket(input);
            const remaining = remainingFreeItems(input.clientAddress, bucket);
            if (bucket && remaining <= 0) {
              throw new StudyError(429, `You have reached the free tier limit of ${normalizedFreeLimits[bucket]} generated ${bucket} today. Upgrade to Pro for more.`);
            }
          }
        }
        return reply(res, req.method === "PUT" ? 202 : 200, jobs.handle(job[1].toLowerCase(), req.headers.authorization, req.method, input));
      } catch (error) {
        return reply(res, error.status ?? 503, { error: error instanceof StudyError ? error.message : "Draft storage is temporarily unavailable." });
      }
    }
    const coaching = req.method === "POST" && req.url === "/v1/question-coaching";
    const clinical = req.method === "POST" && req.url === "/v1/clinical-study";
    const voice = req.method === "POST" && req.url === "/v1/voice";
    const manual = req.method === "POST" && req.url === "/v1/accuracy";
    const batch = req.method === "POST" && req.url === "/v1/accuracy/batch";
    if (!manual && !batch && !voice && !clinical && !coaching && (req.method !== "POST" || req.url !== "/v1/study")) {
      return reply(res, 404, { error: "Unknown study route." });
    }
    try {
      admit(req);
      const body = await readBody(req, req.url === "/v1/study" ? 3100000 : batch ? 260000 : 80000);
      const tier = resolveTier(req, body?.tier);
      if (batch && (!Array.isArray(body?.items) || body.items.length < 1 || body.items.length > 4)) {
        throw new StudyError(400, "Choose 1 to 4 study items for each library check.");
      }
      const input = coaching ? validateCoaching(body) : clinical ? validateClinicalStudy(body) : voice ? validateVoice(body) : batch ? body.items.map(checkItem) : manual ? checkItem(body) : validateInput(body);
      if (!manual && tier === "paid" && !hasPaid) throw new StudyError(503, "The study server is waiting for its AI connection.");
      if (!manual && tier === "free" && !hasFree) throw new StudyError(503, "The free AI tier is not configured on this server.");
      if (batch) {
        if (scanning) throw new StudyError(429, "A library check is running. Try again shortly.");
        if (tier === "paid" && jobs.usage("library") >= scanLimit) throw new StudyError(429, "Today's library check allowance has been used.");
      }
      if (active >= 4) throw new StudyError(429, "The assistant is busy. Try again shortly.");
      active++;
      if (batch) scanning = true;
      const controller = new AbortController();
      res.on("close", () => controller.abort());
      const hasLocalFree = tier === "free" && freeChain.some(entry => entry.kind === "local");
      const timeoutMs = input.mcq?.conceptCoverage || input.images?.length ? 600000 : hasLocalFree ? 300000 : 180000;
      const timeout = setTimeout(() => controller.abort(), timeoutMs);
      const address = clientKey(req);
      const options = {
        apiKey,
        paidGemini,
        freeProviders,
        freeInstantMode,
        clientAddress: address,
        tier,
        send: (url, request) => tier === "free"
          ? freeBudgetedSend(url, request, address)
          : budgetedSend(url, request, batch),
        live,
        evidenceFetch,
        signal: controller.signal
      };
      try {
        if (coaching) return reply(res, 200, await coachQuestion(input, options, verifyGenerated));
        if (clinical) return reply(res, 200, await generateClinicalStudy(input, options, verifyGenerated));
        if (voice) {
          const result = await generateVoice(input, options);
          if (result.reviewCards?.length) {
            const runRemoteReview = verifyGenerated && !(tier === "free" && freeInstantMode);
            const reportOptions = runRemoteReview
              ? options
              : { ...options, apiKey: undefined, paidGemini: undefined, freeProviders: undefined, evidenceFetch: undefined };
            const items = draftItems("anki", { cards: result.reviewCards }, input.material);
            const reports = await verifyItems(items, { ...reportOptions, writer: result.model,
              signal: AbortSignal.any([controller.signal, AbortSignal.timeout(90000)]) });
            result.reviewCards = result.reviewCards.filter((_, i) => !reports[i].holdDraft);
            const reviewer = runRemoteReview ? reports.find(report => report.modelReview?.provider)?.modelReview.provider : null;
            result.reviewModel = reviewer ?? (tier === "free" ? null : paidConfig.reviewModel);
          }
          return reply(res, 200, result);
        }
        if (manual || batch) {
          const reports = await checkTogether(batch ? input : [input], options);
          return reply(res, 200, batch ? { reports } : reports[0]);
        }
        reply(res, 200, await verifiedStudy(input, options));
      } finally {
        clearTimeout(timeout);
        if (batch) scanning = false;
        active--;
      }
    } catch (error) {
      if (error instanceof StudyError) return reply(res, error.status, { error: error.message });
      reply(res, error.name === "AbortError" ? 504 : 502, { error: "The assistant could not finish. Please try again." });
    }
  });
  server.on("close", () => jobs.close());
  return server;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const running = createStudyServer({
    jobDirectory: process.env.STUDY_JOB_DIRECTORY ?? join(dirname(process.env.STUDY_ACCOUNT_STORAGE_PATH ?? "./accounts"), "generation-jobs"),
    jobKeyFile: process.env.STUDY_JOB_KEY_FILE,
    account: {
      storagePath: process.env.STUDY_ACCOUNT_STORAGE_PATH,
      storageKey: process.env.STUDY_ACCOUNT_STORAGE_KEY,
      apple: { clientId: process.env.APPLE_CLIENT_ID, teamId: process.env.APPLE_TEAM_ID,
        keyId: process.env.APPLE_KEY_ID, privateKey: process.env.APPLE_PRIVATE_KEY },
    },
    paidGemini: paidGeminiConfigFromEnv(process.env),
    freeProviders: freeConfigFromEnv(process.env),
    freeInstantMode: process.env.FREE_INSTANT_MODE !== "off",
    freeLimits: {
      questions: positiveInt(process.env.FREE_MAX_QUESTIONS, FREE_TIER_LIMITS.questions),
      cards: positiveInt(process.env.FREE_MAX_CARDS, FREE_TIER_LIMITS.cards),
      cases: positiveInt(process.env.FREE_MAX_CASES, FREE_TIER_LIMITS.cases)
    },
    proAccessTokens: process.env.STUDY_PRO_ACCESS_TOKENS,
    evidenceFetch: fetch,
    supportEmail: process.env.STUDY_SUPPORT_EMAIL,
    verifyGenerated: process.env.VERIFY_GENERATED !== "off",
    dailyLimit: Number(process.env.DAILY_REQUEST_LIMIT ?? 500),
    freeDailyLimit: Number(process.env.FREE_DAILY_REQUEST_LIMIT ?? 40),
    freeGlobalDailyLimit: Number(process.env.FREE_GLOBAL_DAILY_LIMIT ?? 1000)
  }).listen(Number(process.env.PORT ?? 8080), "0.0.0.0");
  const shutdown = () => { running.close(() => process.exit(0)); setTimeout(() => process.exit(0), 5000).unref(); };
  process.once("SIGTERM", shutdown);
  process.once("SIGINT", shutdown);
}
