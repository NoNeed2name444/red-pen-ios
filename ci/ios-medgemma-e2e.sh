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
gguf_file=${MEDGEMMA_GGUF_FILE:-medgemma-2-E4B-it-UD-IQ2_M.gguf}
gguf_url=${MEDGEMMA_GGUF_URL:-"https://huggingface.co/unsloth/medgemma-2-E4B-it-GGUF/resolve/main/${gguf_file}"}
gguf_path="$work/$gguf_file"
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
sysctl -n machdep.cpu.brand_string hw.memsize hw.ncpu || true

# 1. Generate a real medical lecture PDF to import via PDFKit inside the iOS app.
python3 - "$pdf_path" <<'PY'
import sys

out_path = sys.argv[1]
lines = [
    "Stethoscore Cardiology Lecture Notes: Cardiovascular Anatomy and Physiology",
    "1. Coronary Artery Territories: The left anterior descending (LAD) artery supplies",
    "   the anterior wall of the left ventricle and the anterior two-thirds of the",
    "   interventricular septum. The left circumflex (LCx) artery supplies the lateral wall.",
    "   The right coronary artery (RCA) supplies the right ventricle, the inferior wall",
    "   of the left ventricle, and the SA and AV nodes in most right-dominant hearts.",
    "2. Cardiac Valves and Heart Sounds: The mitral (bicuspid) valve separates the left",
    "   atrium from the left ventricle, and the tricuspid valve separates the right atrium",
    "   from the right ventricle. Closure of the mitral and tricuspid valves produces S1",
    "   at the onset of ventricular systole. Closure of the aortic and pulmonary semilunar",
    "   valves produces S2 at the onset of ventricular diastole.",
    "3. Cardiac Conduction System: The sinoatrial (SA) node in the upper right atrium",
    "   is the primary pacemaker. The atrioventricular (AV) node introduces a physiological",
    "   delay allowing atrial contraction to complete ventricular filling before impulses",
    "   conduct rapidly through the bundle of His, bundle branches, and Purkinje fibers.",
    "4. Frank-Starling Mechanism: Increasing ventricular preload (end-diastolic volume)",
    "   stretches cardiac myocytes toward optimal sarcomere overlap, increasing stroke",
    "   volume and cardiac output."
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

llama_pid=''
study_pid=''
device=''
cleanup() {
    if [[ -n "$study_pid" ]]; then kill "$study_pid" 2>/dev/null || true; fi
    if [[ -n "$llama_pid" ]]; then kill "$llama_pid" 2>/dev/null || true; fi
    if [[ -n "$device" ]]; then
        xcrun simctl shutdown "$device" >/dev/null 2>&1 || true
        xcrun simctl delete "$device" >/dev/null 2>&1 || true
    fi
}
trap cleanup EXIT

# 2. Download genuine MedGemma 2 E4B GGUF (3-bit Unsloth Dynamic imatrix, 3.76 GB — fits inside 7 GiB free macOS runner).
echo "Downloading MedGemma 2 E4B GGUF ($gguf_file)..."
curl -fSL --retry 3 --retry-delay 2 -o "$gguf_path" "$gguf_url"
ls -lh "$gguf_path"

threads=$(sysctl -n hw.ncpu 2>/dev/null || echo 3)
start_llama() {
    llama-server \
        -m "$gguf_path" \
        --alias "$medgemma_model" \
        --host 127.0.0.1 \
        --port 11434 \
        --ctx-size 2048 \
        --batch-size 256 \
        --ubatch-size 256 \
        --parallel 1 \
        --threads "$threads" \
        --gpu-layers 0 \
        --no-repack \
        --no-warmup \
        --flash-attn on \
        --cache-type-k q4_0 \
        --cache-type-v q4_0 \
        --jinja \
        --reasoning off \
        > "$diagnostics/llama-server.log" 2>&1 &
    llama_pid=$!

    if ! curl --silent --show-error --fail --retry 90 --retry-delay 2 --retry-connrefused --retry-all-errors \
        http://127.0.0.1:11434/health; then
        echo "llama-server failed to become healthy:" >&2
        tail -n 80 "$diagnostics/llama-server.log" >&2 || true
        exit 1
    fi
    printf '\n'
}

json_warmup() {
    local label=$1
    local reply
    reply=$(curl --silent --show-error --fail http://127.0.0.1:11434/v1/chat/completions \
        -H "Content-Type: application/json" \
        -d "{\"model\":\"$medgemma_model\",\"temperature\":0,\"max_tokens\":24,\"response_format\":{\"type\":\"json_schema\",\"json_schema\":{\"name\":\"ping\",\"strict\":true,\"schema\":{\"type\":\"object\",\"properties\":{\"status\":{\"type\":\"string\"}},\"required\":[\"status\"],\"additionalProperties\":false}}},\"messages\":[{\"role\":\"user\",\"content\":\"Reply with status READY.\"}]}")
    printf 'MedGemma 2 %s reply: %s\n' "$label" "$reply"
}

# Fail-fast verify MedGemma 2 loads and handles JSON schema output before spending ~10 min on xcodebuild.
start_llama
json_warmup "pre-build"
kill "$llama_pid" 2>/dev/null || true
wait "$llama_pid" 2>/dev/null || true
llama_pid=''

# 3. Build Stethoscore.app while the full 7 GiB VM RAM is available to Swift/Xcode (boot Simulator after build).
device=$(xcrun simctl create "Stethoscore MedGemma E2E" "$device_type" "$runtime")

args=(-project Stethoscore.xcodeproj -scheme Stethoscore -configuration Debug
      -sdk "$simulator_sdk"
      -destination "platform=iOS Simulator,id=$device" -derivedDataPath "$work/DerivedData"
      -parallel-testing-enabled NO ONLY_ACTIVE_ARCH=YES)
xcodebuild "${args[@]}" build-for-testing STUDY_API_BASE_URL="" | tee "$diagnostics/build.log"
app="$work/DerivedData/Build/Products/Debug-iphonesimulator/Stethoscore.app"

# Reclaim Swift compiler intermediates and macOS file-cache RAM before booting Simulator + MedGemma 2.
rm -rf "$work/DerivedData/Build/Intermediates.noindex" "$work/DerivedData/Index.noindex" "$work/DerivedData/ModuleCache.noindex" || true
sudo purge 2>/dev/null || purge 2>/dev/null || true

xcrun simctl boot "$device"
xcrun simctl bootstatus "$device" -b
xcrun simctl status_bar "$device" override --time '9:41' --batteryState charged --batteryLevel 100 || true
xcrun simctl ui "$device" appearance light || true
xcrun simctl install "$device" "$app"
xcrun simctl launch "$device" app.stethoscore.rebuild >/dev/null 2>&1 || true
sleep 6
xcrun simctl terminate "$device" app.stethoscore.rebuild >/dev/null 2>&1 || true

vm_stat | head -n 12 || true

# 4. Restart local MedGemma 2 E4B via llama-server alongside the booted iOS Simulator.
start_llama
json_warmup "with-simulator"

# 5. Start the REAL Stethoscore Server wired to local MedGemma 2 (free instant tier).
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

# 6. Run the live MedGemma 2 PDF pipeline inside Stethoscore.app on iPhone 17 Simulator.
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
cp "$diagnostics/study-server.log" "$diagnostics/llama-server.log" "$output/" 2>/dev/null || true
echo "=== Stethoscore Server Log ==="
cat "$diagnostics/study-server.log" 2>/dev/null || true
echo "=== llama-server MedGemma 2 Log (tail) ==="
tail -n 60 "$diagnostics/llama-server.log" 2>/dev/null || true
echo "=== Generated Job Payloads ==="
python3 - "$work/generation-jobs" <<'PY'
import glob, json, os, sys
root = sys.argv[1]
for path in sorted(glob.glob(os.path.join(root, "**", "*.json"), recursive=True)):
    try:
        with open(path) as f:
            data = json.load(f)
        if isinstance(data, dict) and data.get("status"):
            res = data.get("result") or {}
            qs = res.get("questions") or []
            print(f"Job {os.path.basename(path)}: status={data.get('status')} kept={len(qs)} held={len(res.get('held') or [])} provider={res.get('provider') or data.get('provider')}")
            for i, q in enumerate(qs[:5], 1):
                print(f"  Q{i}: {q.get('stem', '')[:160]}")
                print(f"      Answer: {q.get('options', [''])[q.get('correctIndex', 0)] if isinstance(q.get('options'), list) and q.get('options') else ''}")
    except Exception as e:
        print(f"Skipping {path}: {e}")
PY
exit "$status"
