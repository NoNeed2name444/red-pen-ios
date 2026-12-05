// Shared error type and canonical paid-tier model constants for Stethoscore.
// Paid pipeline:
//   - Orchestrator: Gemini 4 Neon (gemini-4-neon)
//   - Parallel Workers: Gemini 3.5 Flash-Lite (gemini-3.5-flash-lite, directly under Gemini 4 Hydrogen)
//   - Reviewer: Gemini 4 Neon (gemini-4-neon)

export const orchestratorModel = "gemini-4-neon";
export const generationModel = "gemini-3.5-flash-lite";
export const reviewModel = "gemini-4-neon";
export const model = generationModel;

export class StudyError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}
