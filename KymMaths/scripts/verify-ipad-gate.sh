#!/usr/bin/env bash
# Automated iPad Simulator Verification Gate for KymMaths-iPad:
# Builds KymMaths-iPad and captures Landscape (1180x820), Portrait (820x1180), and Split View (620x1024)
# in both Light (Paper) and Dusk (Dark), plus AX2 Dynamic Type, shutting down the simulator on exit.
# Run via: agent-verify lock --resource ios-sim -- KymMaths/scripts/verify-ipad-gate.sh [out-dir] [udid]
set -euo pipefail
cd "$(dirname "$0")/.."

OUT="${1:-build/ipad-gate}"
resolve_ipad_udid() {
  if [[ -n "${KYM_SIM:-}" ]]; then echo "$KYM_SIM"; return; fi
  # Prefer an available iPad Pro 13-inch (width >= 960pt), else fall back to any available iPad simulator.
  local found
  found=$(xcrun simctl list devices available | grep -E "iPad Pro 13-inch" | grep -oE "[0-9A-F]{8}-([0-9A-F]{4}-){3}[0-9A-F]{12}" | head -1 || true)
  if [[ -z "$found" ]]; then
    found=$(xcrun simctl list devices available | grep -E "iPad" | grep -oE "[0-9A-F]{8}-([0-9A-F]{4}-){3}[0-9A-F]{12}" | head -1 || true)
  fi
  echo "$found"
}
UDID="${2:-$(resolve_ipad_udid)}"
if [[ -z "$UDID" ]]; then
  echo "ERROR: No available iPad Simulator found. Install an iPad Simulator runtime or pass a UDID." >&2
  exit 1
fi
DD="build/ios-check"
mkdir -p "$OUT"

cleanup() {
  xcrun simctl ui "$UDID" appearance light >/dev/null 2>&1 || true
  xcrun simctl ui "$UDID" content_size large >/dev/null 2>&1 || true
  xcrun simctl shutdown "$UDID" >/dev/null 2>&1 || true
}
trap cleanup EXIT

echo "==> 1. Running design & kym_maths consumer token lint"
scripts/check-design.sh
if ! CONSUMER_OUT=$(node ../../teaching_kit/scripts/check-consumers.mjs --lint 2>&1); then
  echo "$CONSUMER_OUT"
  if echo "$CONSUMER_OUT" | grep -qE "^FAIL[[:space:]]+(kym_maths|kym_book_kit atlas runtime)"; then
    exit 1
  fi
  echo "  (Note: unrelated sibling consumer lint failed; kym_maths & atlas runtime checks passed.)"
fi

echo "==> 2. Building KymMaths-iPad for simulator $UDID"
xcodebuild build -project KymMaths.xcodeproj -scheme KymMaths-iPad \
  -destination "id=$UDID" -configuration Debug CODE_SIGNING_ALLOWED=NO \
  -derivedDataPath "$DD" -quiet

APP=$(find "$DD/Build/Products/Debug-iphonesimulator" -maxdepth 1 -name '*.app' | head -1)
BID=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Info.plist")

echo "==> 3. Booting simulator & installing $BID"
xcrun simctl boot "$UDID" >/dev/null 2>&1 || true
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 || true
xcrun simctl uninstall "$UDID" "$BID" >/dev/null 2>&1 || true
xcrun simctl install "$UDID" "$APP"

capture() {
  local link="$1" wait="$2" name="$3"; shift 3
  xcrun simctl launch --terminate-running-process "$UDID" "$BID" -KymDeepLink "$link" "$@" >/dev/null
  sleep "$wait"
  xcrun simctl io "$UDID" screenshot --type=png "$OUT/$name.png" >/dev/null
  echo "  saved $OUT/$name.png"
}

run_viewport_pass() {
  local label="$1" appearance="$2" content_size="$3"; shift 3
  echo "==> Capturing $label ($appearance, $content_size)"
  xcrun simctl ui "$UDID" appearance "$appearance"
  xcrun simctl ui "$UDID" content_size "$content_size"
  capture today/fuzzy 3.5 "${label}-${appearance}-today-fuzzy" -KymSeedFuzzyCh 5 "$@"
  capture chapter/5/read/board 4.5 "${label}-${appearance}-ch05-board" "$@"
  capture chapter/1/review 3.5 "${label}-${appearance}-ch01-review-pdf" "$@"
  capture proof/2/split-scratch 3.5 "${label}-${appearance}-proof-scratch" "$@"
}

# Landscape 1180x820 (Light + Dusk)
run_viewport_pass "landscape-1180x820" light large -KymDebugViewport 1180x820
run_viewport_pass "landscape-1180x820" dark large -KymDebugViewport 1180x820

# Portrait 820x1180 (Light + Dusk)
run_viewport_pass "portrait-820x1180" light large -KymDebugViewport 820x1180
run_viewport_pass "portrait-820x1180" dark large -KymDebugViewport 820x1180

# Split View 620x1024 (Light + Dusk + AX2 Dynamic Type)
run_viewport_pass "split-620x1024" light large -KymDebugViewport 620x1024
run_viewport_pass "split-620x1024" dark large -KymDebugViewport 620x1024
run_viewport_pass "split-620x1024-ax2" light accessibility-large -KymDebugViewport 620x1024

echo "==> iPad Simulator Verification Gate PASSED ($(ls -1 "$OUT"/*.png | wc -l | tr -d ' ') screenshots in $OUT)"
