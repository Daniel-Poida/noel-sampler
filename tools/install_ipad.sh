#!/usr/bin/env bash
# Builds the iPadOS app (Rust engine + Flutter) and installs it on a connected
# physical iPad.
#
# Prerequisites (one time):
#   1. Xcode > Settings > Accounts: add your Apple ID (Personal Team is enough).
#   2. Connect the iPad by USB, unlock it, tap "Trust".
#   3. On iPad (iPadOS 16+): Settings > Privacy & Security > Developer Mode > On.
#   4. On first install: Settings > General > VPN & Device Management >
#      Developer App > trust "Apple Development: <your email>".
#
# Usage:
#   tools/install_ipad.sh [--no-install] [--device <UDID>]
#   DEVELOPMENT_TEAM=XXXXXXXXXX tools/install_ipad.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_SRC="$ROOT/apps/sampler"
IOS="$APP_SRC/ios"
BUNDLE_ID="app.noel.sampler.noelSampler"
FLUTTER="${FLUTTER:-/Users/eloy/development/flutter/bin/flutter}"
if [[ ! -x "$FLUTTER" ]]; then
  FLUTTER="$(command -v flutter || true)"
fi
if [[ -z "$FLUTTER" ]]; then
  echo "flutter not found in PATH" >&2
  exit 1
fi

INSTALL=1
DEVICE="${IPAD_DEVICE:-}"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-install) INSTALL=0; shift ;;
    --device) DEVICE="${2:?missing device}"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

echo "==> 1/5 Rust engine for iOS (aarch64-apple-ios)"
cargo build --release --manifest-path "$ROOT/native/Cargo.toml" \
  -p sampler-ffi --target aarch64-apple-ios
mkdir -p "$IOS/Runner/Frameworks"
cp "$ROOT/native/target/aarch64-apple-ios/release/libsampler_ffi.a" \
  "$IOS/Runner/Frameworks/libsampler_ffi.a"

echo "==> 2/5 Flutter dependencies"
cd "$APP_SRC"
"$FLUTTER" pub get >/dev/null

echo "==> 3/5 Signing team"
TEAM="${DEVELOPMENT_TEAM:-}"
if [[ -z "$TEAM" ]]; then
  TEAM="$(sed -n 's/^DEVELOPMENT_TEAM = \([A-Z0-9]*\).*/\1/p' \
    "$IOS/Flutter/Local.xcconfig" 2>/dev/null | head -1)"
fi
if [[ -z "$TEAM" ]]; then
  TEAM="$(security find-identity -v -p codesigning 2>/dev/null |
    sed -n 's/.*Apple Development: .* (\([A-Z0-9]\{10\}\)).*/\1/p' | head -1)"
fi
if [[ -z "$TEAM" ]]; then
  TEAM="$(defaults read com.apple.dt.Xcode IDEProvisioningTeamByIdentifier 2>/dev/null |
    grep -m1 'teamID' | sed 's/.*= *"\(.*\)";/\1/' || true)"
fi
if [[ -z "$TEAM" ]]; then
  echo "No Apple Development team found." >&2
  echo "Open Xcode > Settings > Accounts, add your Apple ID," >&2
  echo "then run this script again (or pass DEVELOPMENT_TEAM=XXXXXXXXXX)." >&2
  exit 1
fi
echo "    Signing team: $TEAM"
cat > "$IOS/Flutter/Local.xcconfig" <<EOF
DEVELOPMENT_TEAM = $TEAM
CODE_SIGN_STYLE = Automatic
EOF

echo "==> 4/5 iOS release build"
if [[ "$INSTALL" == 1 ]]; then
  if [[ -z "$DEVICE" ]]; then
    TMP_JSON="$(mktemp -t devicectl_devices)"
    xcrun devicectl list devices --timeout 15 --json-output "$TMP_JSON" >/dev/null
    DEVICE="$(jq -r '.result.devices[]
      | select(.properties.hardware.fidelity == "physical"
          and .properties.hardware.productFamily == "iPad"
          and .properties.connection.state == "connected")
      | .properties.hardware.udid' "$TMP_JSON" | head -1)"
    rm -f "$TMP_JSON"
  fi
  if [[ -z "$DEVICE" ]]; then
    echo "No physical iPad found." >&2
    echo "Connect the iPad by USB, unlock it, tap Trust," >&2
    echo "then retry (or pass --device <UDID>)." >&2
    exit 1
  fi
  echo "    Device: $DEVICE"
  # Regenerates ios/Flutter/Generated.xcconfig so Info.plist picks up the
  # current pubspec version/build number before the direct xcodebuild call.
  "$FLUTTER" build ios --release --config-only >/dev/null
  DD="$APP_SRC/build/ios_device"
  (
    cd "$IOS"
    xcodebuild -workspace Runner.xcworkspace -scheme Runner \
      -configuration Release \
      -destination "platform=iOS,id=$DEVICE" \
      -allowProvisioningUpdates \
      -derivedDataPath "$DD" build >/dev/null
  )
  APP="$DD/Build/Products/Release-iphoneos/Runner.app"
else
  "$FLUTTER" build ios --release
  APP="$APP_SRC/build/ios/iphoneos/Runner.app"
fi

if [[ "$INSTALL" == 0 ]]; then
  echo "Built: $APP"
  exit 0
fi

echo "==> 5/5 Install on iPad"
xcrun devicectl device install app --device "$DEVICE" "$APP" | tail -6
echo "Installed $BUNDLE_ID on $DEVICE"
echo "If this is the first launch: on iPad open Settings > General >"
echo "VPN & Device Management > Developer App and trust Apple Development."
