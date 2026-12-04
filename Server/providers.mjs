// Unified paid/free provider router for Stethoscore.
//   - Paid tier: Claude Haiku 5.5 (generation) -> Claude Opus 5.5 (review)
//   - Free tier: Google Gemini -> Cloudflare Workers AI (with cross-family review)

import { generationModel, haiku, opus, reviewModel, StudyError } from "./opus.mjs";
import { configuredFreeProviders, freeConfigFromEnv, freeGenerate, freeReview } from "./free-providers.mjs";

export { configuredFreeProviders, freeConfigFromEnv, generationModel, reviewModel, StudyError };

export async function generateWithTier(request, options = {}) {
  if (options.tier === "free") {
    const result = await freeGenerate(request, options);
    return { data: result.data, model: result.model, provider: result.provider, tier: "free" };
  }
  const data = await haiku(request, options);
  return { data, model: generationModel, provider: "anthropic", tier: "paid" };
}

export async function reviewWithTier(request, options = {}) {
  if (options.tier === "free") {
    const result = await freeReview(request, options);
    return { data: result.data, model: result.model, provider: result.provider, tier: "free" };
  }
  const data = await opus(request, options);
  return { data, model: reviewModel, provider: "anthropic", tier: "paid" };
}
