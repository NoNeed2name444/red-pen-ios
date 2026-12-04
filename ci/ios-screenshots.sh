#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
output=${1:?Supply an output directory for the PNGs and simulator app}
mkdir -p "$output"
output=$(cd "$output" && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/stethoscore.XXXXXXXX")
diagnostics="${RUNNER_TEMP:-$work}/stethoscore-diagnostics"
mkdir -p "$diagnostics"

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
printf 'Building with %s on %s (%s)\n' "$simulator_sdk" "$device_type" "$runtime"

# A fresh device makes the first-use and persistence checks repeatable.
device=$(xcrun simctl create "Stethoscore screenshots" "$device_type" "$runtime")
study_pid=''
cleanup() {
    if [[ -n "$study_pid" ]]; then kill "$study_pid" 2>/dev/null || true; fi
    xcrun simctl shutdown "$device" >/dev/null 2>&1 || true
    xcrun simctl delete "$device" >/dev/null 2>&1 || true
}
trap cleanup EXIT

# Simulator tests use the real HTTP server with a deterministic provider response.
# The app bundle carries only the configured shared HTTPS address.
node ci/study-test-server.mjs > "$work/study-server.log" 2>&1 &
study_pid=$!
fixture=http://127.0.0.1:18764

curl --silent --show-error --fail --retry 8 --retry-connrefused "$fixture/health"
xcrun simctl boot "$device"

args=(-project Stethoscore.xcodeproj -scheme Stethoscore -configuration Debug
      -sdk "$simulator_sdk"
      -destination "platform=iOS Simulator,id=$device" -derivedDataPath "$work/DerivedData"
      -parallel-testing-enabled NO ONLY_ACTIVE_ARCH=YES)
xcodebuild "${args[@]}" build-for-testing STUDY_API_BASE_URL="${STUDY_API_BASE_URL:-}" | tee "$diagnostics/build.log"
app="$work/DerivedData/Build/Products/Debug-iphonesimulator/Stethoscore.app"
ditto -c -k --keepParent "$app" "$output/Stethoscore-simulator.zip"
if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
    printf 'build_created=true\n' >> "$GITHUB_OUTPUT"
fi

xcrun simctl bootstatus "$device" -b
xcrun simctl status_bar "$device" override --time '9:41' --batteryState charged --batteryLevel 100
plutil -p "$app/Info.plist" > "$diagnostics/app-info.txt"
status=0
for theme in light dark; do
    if [[ $theme == dark ]]; then
        # Clear the sample authored by the first pass on this disposable device.
        xcrun simctl uninstall "$device" app.stethoscore.rebuild
    fi
    xcrun simctl ui "$device" appearance "$theme"
    xcrun simctl ui "$device" appearance
    # The first launch on this disposable device compiles the shaders and opens the store.
    # Doing it here keeps the capture suite from depending on a cold simulator.
    xcrun simctl install "$device" "$app"
    xcrun simctl launch "$device" app.stethoscore.rebuild >/dev/null 2>&1 || true
    sleep 12
    xcrun simctl terminate "$device" app.stethoscore.rebuild >/dev/null 2>&1 || true
    case "$theme" in
        light) test_names=(testLightExpandedStudy testLightFirstRun testLightLibraryRedesign testLightPracticeRedesign) ;;
        dark) test_names=(testDarkExpandedStudy testDarkFirstRun testDarkLibraryRedesign testDarkPracticeRedesign) ;;
    esac
    case "${STUDY_CLASSIC_PREVIEW:-0}" in
        1) test_names=(testClassicArrangements) ;;
        changes) test_names=(testChangesShowcase) ;;
        tour) test_names=(testFirstRunWalkthroughAndSettings testInterruptedWalkthroughResumesItsChapter testLiveGuideAdvancesWithRealQuizControls) ;;
    esac
    result="$diagnostics/$theme.xcresult"
    only=()
    for test_name in "${test_names[@]}"; do
        only+=("-only-testing:StethoscoreUITests/StudyScreenshots/$test_name")
    done
    if ! xcodebuild "${args[@]}" test-without-building -resultBundlePath "$result" "${only[@]}" | tee "$diagnostics/$theme.log"; then
        status=1
    fi
    xcrun xcresulttool export attachments --path "$result" --output-path "$work/$theme-attachments"
done
python3 ci/export-screenshots.py "$output/screenshots" "$work/light-attachments" "$work/dark-attachments"
exit "$status"
