#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
output=${1:?Supply an output directory for screenshots and logs}
mkdir -p "$output"
output=$(cd "$output" && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/stethoscore-medgemma.XXXXXXXX")
diagnostics="${RUNNER_TEMP:-$work}/stethoscore-medgemma-diagnostics"
mkdir -p "$diagnostics"

medgemma_model=${MEDGEMMA_MODEL:-medgemma2}
pdf_path="/tmp/stethoscore-medgemma-lecture.pdf"
sdk_version=${STUDY_IOS_SDK_VERSION:-27.2}
simulator_sdk="iphonesimulator$sdk_version"
runtime=${STUDY_SIM_RUNTIME:-com.apple.CoreSimulator.SimRuntime.iOS-27-2}
device_type=${STUDY_SIM_DEVICE:-com.apple.CoreSimulator.SimDeviceType.iPhone-17}

for platform in iphoneos iphonesimulator; do
    available=$(xcrun --sdk "$platform" --show-sdk-version)
    if [[ "$available" != "$sdk_version" ]]; then
        printf 'Expected %s SDK %s. Xcode reports %s.\n' "$platform" "$sdk_version" "$available" >&2
        exit 1
    fi
done
xcodebuild -version
sysctl -n machdep.cpu.brand_string hw.memsize || true

# 1. Generate a real medical lecture PDF to import via PDFKit inside the iOS app.
python3 - "$pdf_path" <<'PY'
import sys

out_path = sys.argv[1]
lines = [
    "Stethoscore Cardiology Lecture Notes: Acute Coronary Syndromes and Heart Failure",
    "1. Coronary Anatomy: The left anterior descending (LAD) artery supplies the anterior wall",
    "   of the left ventricle and the anterior two-thirds of the interventricular septum.",
    "   Occlusion of the right coronary artery (RCA) causes inferior wall STEMI with ST",
    "   elevations in leads II, III, and aVF and frequently impairs the AV node.",
    "2. Cardiac Biomarkers: High-sensitivity cardiac troponin I and T rise within 2 to 3 hours",
    "   of myocardial necrosis, peak around 24 hours, and remain elevated for 7 to 10 days.",
    "   CK-MB returns to baseline within 48 to 72 hours, making it useful to detect reinfarction.",
    "3. Heart Failure (HFrEF): Left ventricular ejection fraction <= 40 percent.",
    "   Loop diuretics (furosemide) relieve congestion but do not reduce mortality.",
    "4. Post-MI Complications: Free wall rupture occurs 3 to 7 days after transmural MI and",
    "   presents with sudden cardiogenic shock, muffled heart sounds, and PEA (cardiac tamponade).",
    "   Dressler syndrome is autoimmune fibrinous pericarditis occurring 2 to 6 weeks post-MI",
    "   with pleuritic chest pain relieved by leaning forward and diffuse ST elevations."
]

def esc(s):
    return s.replace("\\", "\\\\").replace("(", "\\(").replace(")", "\\)")

ops = ["BT", "/F1 11 Tf", "50 750 Td", "16 TL"]
for i, line in enumerate(lines):
    ops.append(f"({esc(line)}) Tj" if i == 0 else f"T* ({esc(line)}) Tj")
ops.append("ET")
stream = "\n".join(ops).encode("latin-1")

objs = [
    b"1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n",
    b"2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n",
    b"3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>\nendobj\n",
    b"4 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\n",
    f"5 0 obj\n<< /Length {len(stream)} >>\nstream\n".encode("latin-1") + stream + b"\nendstream\nendobj\n",
]
pdf = bytearray(b"%PDF-1.4\n")
offsets = [0]
for obj in objs:
    offsets.append(len(pdf))
    pdf.extend(obj)
xref = len(pdf)
pdf.extend(f"xref\n0 {len(objs)+1}\n0000000000 65535 f \n".encode("latin-1"))
for off in offsets[1:]:
    pdf.extend(f"{off:010d} 00000 n \n".encode("latin-1"))
pdf.extend(f"trailer\n<< /Size {len(objs)+1} /Root 1 0 R >>\nstartxref\n{xref}\n%%EOF\n".encode("latin-1"))
with open(out_path, "wb") as f:
    f.write(pdf)
print(f"Created real PDF at {out_path} ({len(pdf)} bytes)")
PY

ollama_pid=''
study_pid=''
device=''
cleanup() {
    if [[ -n "$study_pid" ]]; then kill "$study_pid" 2>/dev/null || true; fi
    if [[ -n "$ollama_pid" ]]; then kill "$ollama_pid" 2>/dev/null || true; fi
    if [[ -n "$device" ]]; then
        xcrun simctl shutdown "$device" >/dev/null 2>&1 || true
        xcrun simctl delete "$device" >/dev/null 2>&1 || true
    fi
}
trap cleanup EXIT

# 2. Start local Ollama (Apple Silicon Metal GPU) and pull MedGemma 2.
if ! curl --silent --fail http://127.0.0.1:11434/api/tags >/dev/null 2>&1; then
    OLLAMA_KEEP_ALIVE="30m" OLLAMA_NUM_PARALLEL="2" OLLAMA_CONTEXT_LENGTH="8192" \
        ollama serve > "$diagnostics/ollama.log" 2>&1 &
    ollama_pid=$!
    curl --silent --show-error --fail --retry 20 --retry-delay 1 --retry-connrefused http://127.0.0.1:11434/api/tags >/dev/null
fi
ollama pull "$medgemma_model"
ollama list | tee "$diagnostics/ollama-models.txt"

# 3. Start the REAL Stethoscore Server wired to local MedGemma 2 (free instant tier).
PORT=18764 \
LOCAL_LLM_BASE_URL="http://127.0.0.1:11434/v1" \
LOCAL_LLM_MODELS="$medgemma_model" \
LOCAL_LLM_REASONING_EFFORT="none" \
FREE_INSTANT_MODE="on" \
FREE_MAX_QUESTIONS="40" \
FREE_MAX_CARDS="40" \
FREE_MAX_CASES="10" \
STUDY_JOB_DIRECTORY="$work/generation-jobs" \
node Server/server.mjs > "$diagnostics/study-server.log" 2>&1 &
study_pid=$!

health=$(curl --silent --show-error --fail --retry 12 --retry-delay 1 --retry-connrefused http://127.0.0.1:18764/health)
printf 'Live Stethoscore /health: %s\n' "$health"
echo "$health" | node -e '
const h = JSON.parse(require("node:fs").readFileSync(0, "utf8"));
if (!h.freeTier?.configured || !h.freeTier?.instant || !h.freeTier?.providers?.includes("local")) process.exit(1);
if (h.freeTier.limits.questions !== 40 || h.freeTier.limits.cards !== 40 || h.freeTier.limits.cases !== 10) process.exit(1);
'

# 4. Boot fresh iPhone 17 Simulator, build Stethoscore.app, and run the live MedGemma PDF UI test.
device=$(xcrun simctl create "Stethoscore MedGemma E2E" "$device_type" "$runtime")
xcrun simctl boot "$device"

args=(-project Stethoscore.xcodeproj -scheme Stethoscore -configuration Debug
      -sdk "$simulator_sdk"
      -destination "platform=iOS Simulator,id=$device" -derivedDataPath "$work/DerivedData"
      -parallel-testing-enabled NO ONLY_ACTIVE_ARCH=YES)
xcodebuild "${args[@]}" build-for-testing STUDY_API_BASE_URL="" | tee "$diagnostics/build.log"
app="$work/DerivedData/Build/Products/Debug-iphonesimulator/Stethoscore.app"

xcrun simctl bootstatus "$device" -b
xcrun simctl status_bar "$device" override --time '9:41' --batteryState charged --batteryLevel 100
xcrun simctl ui "$device" appearance light
xcrun simctl install "$device" "$app"
xcrun simctl launch "$device" app.stethoscore.rebuild >/dev/null 2>&1 || true
sleep 8
xcrun simctl terminate "$device" app.stethoscore.rebuild >/dev/null 2>&1 || true

result="$diagnostics/medgemma-e2e.xcresult"
status=0
if ! STUDY_TEST_PDF_PATH="$pdf_path" xcodebuild "${args[@]}" test-without-building \
    -resultBundlePath "$result" \
    -only-testing:StethoscoreUITests/StudyScreenshots/testLiveMedGemmaPDFPipeline | tee "$diagnostics/e2e.log"; then
    status=1
fi

xcrun xcresulttool export attachments --path "$result" --output-path "$work/attachments" || true
mkdir -p "$output/screenshots"
python3 - "$work/attachments" "$output/screenshots" <<'PY'
import os, shutil, sys
src, dst = sys.argv[1], sys.argv[2]
for root, _, files in os.walk(src):
    for f in files:
        if f.lower().endswith(".png"):
            shutil.copy2(os.path.join(root, f), os.path.join(dst, f))
print("Exported screenshots:", sorted(os.listdir(dst)))
PY
cp "$diagnostics/study-server.log" "$diagnostics/ollama.log" "$output/" 2>/dev/null || true
exit "$status"
