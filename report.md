# Accuracy model trained-2026-11-29-1098

1098 items (cross-validated, 5 folds by question) · L2 0.1

| | Log loss | Brier | AUC | Calibration error (ECE) |
|---|---|---|---|---|
| Trained (held-out) | 0.312 | 0.091 | 0.940 | 0.046 |
| Current weights | 0.306 | 0.088 | 0.943 | 0.047 |

**Verified** at P ≥ 0.92: precision 97.4%, recall 46.5% of accurate items (235 items).
**Flagged** at P < 0.81: precision 80.0%, recall 94.0% of wrong items (711 items).

## Calibration (held-out)

| P(accurate) | Items | Mean P | Actually accurate |
|---|---|---|---|
| 0.0–0.1 | 326 | 1.3% | 3.7% |
| 0.1–0.2 | 93 | 16.1% | 12.9% |
| 0.2–0.3 | 133 | 23.8% | 13.5% |
| 0.3–0.4 | 44 | 33.1% | 43.2% |
| 0.4–0.5 | 31 | 44.6% | 29.0% |
| 0.5–0.6 | 19 | 55.6% | 78.9% |
| 0.6–0.7 | 22 | 66.0% | 81.8% |
| 0.7–0.8 | 33 | 73.9% | 87.9% |
| 0.8–0.9 | 135 | 85.1% | 83.0% |
| 0.9–1.0 | 262 | 94.6% | 95.0% |

## By kind of item

| Variant | Items | Flagged | Verified |
|---|---|---|---|
| correct | 493 | 28.8% | 46.5% |
| swapped-key | 348 | 99.7% | 0.0% |
| wrong-everywhere | 228 | 95.2% | 1.8% |
| corrupted-explanation | 29 | 17.2% | 6.9% |

## By exam slice (held-out)

| Slice | Items | AUC | Accurate verified | Wrong flagged |
|---|---|---|---|---|
| usmle-step2-3 | 319 | 0.9803 | 55.9% | 98.3% |
| usmle-step1 | 350 | 0.9852 | 64.3% | 100.0% |
| neetpg-aiims | 429 | 0.8677 | 24.9% | 86.0% |

## Management questions, per exam

Each exam's stricter Verified cut-off for management questions ("next best step", "most appropriate treatment") on its style slice, against the shared one.

| Exam | Slice | Strictness | Items | Cut-off | Precision (shared → own) | Accurate verified (shared → own) |
|---|---|---|---|---|---|---|
| step2ck | usmle-step2-3 | 0.5 | 94 | 0.955 | 100.0% → 100.0% | 62.8% → 11.6% |
| step3 | usmle-step2-3 | 0.6 | 94 | 0.962 | 100.0% → 100.0% | 62.8% → 2.3% |
| comlex2 | usmle-step2-3 | 0.5 | 94 | 0.955 | 100.0% → 100.0% | 62.8% → 11.6% |
| plab1 | usmle-step2-3 | 0.3 | 94 | 0.941 | 100.0% → 100.0% | 62.8% → 48.8% |
| mrcp1 | usmle-step2-3 | 0.2 | 94 | 0.934 | 100.0% → 100.0% | 62.8% → 60.5% |
| mrcsA | neetpg-aiims | 0.2 | 14 | 0.934 | 66.7% → 66.7% | 33.3% → 33.3% |
| mccqe1 | usmle-step2-3 | 0.4 | 94 | 0.948 | 100.0% → 100.0% | 62.8% → 32.6% |
| amc | usmle-step2-3 | 0.3 | 94 | 0.941 | 100.0% → 100.0% | 62.8% → 48.8% |
| neetpg | neetpg-aiims | 0.1 | 14 | 0.927 | 66.7% → 66.7% | 33.3% → 33.3% |
| inicet | neetpg-aiims | 0.1 | 14 | 0.927 | 66.7% → 66.7% | 33.3% → 33.3% |
| fmge | neetpg-aiims | 0.1 | 14 | 0.927 | 66.7% → 66.7% | 33.3% → 33.3% |
| smle | usmle-step2-3 | 0.2 | 94 | 0.934 | 100.0% → 100.0% | 62.8% → 60.5% |
| dha | usmle-step2-3 | 0.2 | 94 | 0.934 | 100.0% → 100.0% | 62.8% → 60.5% |
| doh | usmle-step2-3 | 0.2 | 94 | 0.934 | 100.0% → 100.0% | 62.8% → 60.5% |
| mohap | usmle-step2-3 | 0.2 | 94 | 0.934 | 100.0% → 100.0% | 62.8% → 60.5% |
| qchp | usmle-step2-3 | 0.2 | 94 | 0.934 | 100.0% → 100.0% | 62.8% → 60.5% |
| omsb | usmle-step2-3 | 0.2 | 94 | 0.934 | 100.0% → 100.0% | 62.8% → 60.5% |
| emle | usmle-step2-3 | 0.2 | 94 | 0.934 | 100.0% → 100.0% | 62.8% → 60.5% |
| ifom | usmle-step2-3 | 0.4 | 94 | 0.948 | 100.0% → 100.0% | 62.8% → 32.6% |

## Weights

| Feature | Weight |
|---|---|
| bias | 2.6473 |
| rule_severe | -5.7749 |
| rule_minor | 0.7382 |
| risk_max | 0.4268 |
| risk_mean | -1.5735 |
| flag_frac | -2.0008 |
| disagree | -0.4929 |
| voters | -0.1945 |
| key_disagree | -4.0927 |
| ev_support | 0.1923 |
| ev_contradict | -1.8445 |
| ev_count | -1.0941 |
| source_match | -1.2523 |
| no_source | 0.184 |
| no_models | 0 |
| kind_mcq | 0.6248 |
| kind_card | -0.6248 |
| kind_case | 0 |
| kind_osce | 0 |
| kind_page | 0 |

**Not better than the current weights: kept the current ones.**
