// Unified paid/free provider router for Stethoscore:
//   - Paid tier: Gemini 4 Neon orchestrator -> parallel Gemini 3.5 Flash-Lite workers
//                (the model directly under Gemini 4 Hydrogen) -> Gemini 4 Neon reviewer
//   - Free tier: Local MedGemma 2 server (instant) -> optional Gemini / Cloudflare fallback

import { StudyError } from "./opus.mjs";
import {
  DEFAULT_PAID_PARALLELISM,
  flashLiteGenerate,
  isPaidGeminiConfigured,
  neonOrchestrate,
  neonReview,
  orchestratorModel,
  paidGeminiConfigFromEnv,
  resolvePaidGeminiConfig,
  reviewModel,
  runParallelWorkers,
  workerModel as generationModel
} from "./paid-gemini.mjs";
import {
  configuredFreeProviders,
  freeConfigFromEnv,
  freeGenerate,
  freeReview
} from "./free-providers.mjs";

export {
  configuredFreeProviders,
  DEFAULT_PAID_PARALLELISM,
  flashLiteGenerate,
  freeConfigFromEnv,
  generationModel,
  isPaidGeminiConfigured,
  neonOrchestrate,
  neonReview,
  orchestratorModel,
  paidGeminiConfigFromEnv,
  resolvePaidGeminiConfig,
  reviewModel,
  runParallelWorkers,
  StudyError
};

export async function orchestrateWithTier(request, options = {}) {
  if (options.tier === "free") {
    const result = await freeGenerate(request, options);
    return { data: result.data, model: result.model, provider: result.provider, tier: "free" };
  }
  const result = await neonOrchestrate(request, options);
  return { data: result.data, model: result.model, provider: result.provider, tier: "paid" };
}

export async function generateWithTier(request, options = {}) {
  if (options.tier === "free") {
    const result = await freeGenerate(request, options);
    return { data: result.data, model: result.model, provider: result.provider, tier: "free" };
  }
  const result = await flashLiteGenerate(request, options);
  return { data: result.data, model: result.model, provider: result.provider, tier: "paid" };
}

export async function reviewWithTier(request, options = {}) {
  if (options.tier === "free") {
    const result = await freeReview(request, options);
    return { data: result.data, model: result.model, provider: result.provider, tier: "free" };
  }
  const result = await neonReview(request, options);
  return { data: result.data, model: result.model, provider: result.provider, tier: "paid" };
}
