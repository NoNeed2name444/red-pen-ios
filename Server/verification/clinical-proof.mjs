import registry from "./criteria/registry.js";
import { mentions, readSpan } from "./lexicon.js";
import { checkVignette, evaluateRule, itemDigest, VIGNETTE_PROOF_VERSION } from "./vignette-proof.js";

// Suggest a packet only from the original registry's exact stem spans.
// Only the original checker can accept it, including every distractor and rationale.
export function clinicalProof(item) {
  if (item.kind !== "mcq") return null;
  if (item.vignette) return checkVignette(item, item.vignette);
  let refusal = null;
  for (const rule of registry.rules) {
    if (rule.kind !== "criteria") continue;
    const slots = [...new Set(rule.formal.criteria.map(criterion => criterion.slot))];
    const candidates = slots.flatMap(slot => mentions(slot, item.stem).flatMap(at => {
      const text = item.stem.slice(...at);
      const read = readSpan(slot, text);
      return read ? [{ slot, at, text, value: read.value }] : [];
    }));
    if (candidates.length > 24) continue;
    const result = evaluateRule(rule, candidates);
    if (!result.fires) continue;
    const findings = [...new Set(Object.values(result.used).flat())]
      .map((finding, index) => ({ id: `f${index + 1}`, ...finding }));
    const packet = {
      v: VIGNETTE_PROOF_VERSION, item: itemDigest(item), key: item.key, findings,
      proves: { rule: rule.id, ver: rule.version, uses: findings.map(finding => finding.id) },
      eliminates: item.options.flatMap((_, option) => option === item.key ? [] : [{ option, by: "exclusive" }])
    };
    const checked = checkVignette(item, packet);
    if (checked.ok) return checked;
    refusal ??= checked;
  }
  return refusal;
}
