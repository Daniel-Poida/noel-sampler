#!/usr/bin/env bash
# Builds the macOS VST3 instrument bundle (arm64), embeds the factory pack and
# installs it into ~/Library/Audio/Plug-Ins/VST3.
#
# Usage: tools/build_vst3.sh [--no-install]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PKG="noel-sampler-vst"
DISPLAY_NAME="Noel Sampler"
VERSION="$(sed -n 's/^version = "\([0-9.]*\)"/\1/p' "$ROOT/native/crates/sampler-vst/Cargo.toml" | head -1)"
BUNDLE="$ROOT/dist/$DISPLAY_NAME.vst3"
DIST_DIR="$ROOT/dist"

INSTALL=1
if [[ "${1:-}" == "--no-install" ]]; then
  INSTALL=0
fi

if [[ "$(uname -s)" == "Darwin" && -d /Library/Developer/CommandLineTools ]]; then
  export DEVELOPER_DIR="${DEVELOPER_DIR:-/Library/Developer/CommandLineTools}"
fi

echo "==> 1/4 Rust VST3 plugin ($PKG $VERSION)"
cargo build --release --manifest-path "$ROOT/native/Cargo.toml" -p "$PKG"
DYLIB="$ROOT/native/target/release/libnoel_sampler_vst.dylib"
if [[ ! -f "$DYLIB" ]]; then
  echo "VST3 library not found: $DYLIB" >&2
  exit 1
fi

echo "==> 2/4 Assemble $DISPLAY_NAME.vst3 bundle"
rm -rf "$BUNDLE"
mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"
cp "$DYLIB" "$BUNDLE/Contents/MacOS/$DISPLAY_NAME"
chmod +x "$BUNDLE/Contents/MacOS/$DISPLAY_NAME"
printf 'BNDL????' > "$BUNDLE/Contents/PkgInfo"
cat > "$BUNDLE/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>$DISPLAY_NAME</string>
  <key>CFBundleIdentifier</key>
  <string>com.danielpoida.noel-sampler.vst3</string>
  <key>CFBundleName</key>
  <string>$DISPLAY_NAME</string>
  <key>CFBundleDisplayName</key>
  <string>$DISPLAY_NAME</string>
  <key>CFBundlePackageType</key>
  <string>BNDL</string>
  <key>CFBundleSignature</key>
  <string>????</string>
  <key>CFBundleShortVersionString</key>
  <string>$VERSION</string>
  <key>CFBundleVersion</key>
  <string>$VERSION</string>
  <key>LSMinimumSystemVersion</key>
  <string>12.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSHumanReadableCopyright</key>
  <string>Noel Sampler VST3</string>
</dict>
</plist>
PLIST
ditto "$ROOT/content/factory_pack" "$BUNDLE/Contents/Resources/factory_pack"

echo "==> 3/4 Ad-hoc sign"
codesign --force --sign - "$BUNDLE/Contents/MacOS/$DISPLAY_NAME"
codesign --force --sign - "$BUNDLE"
codesign --verify --deep --strict "$BUNDLE"
echo "    Signed: $BUNDLE ($(du -sh "$BUNDLE" | cut -f1))"

if [[ "$INSTALL" == 1 ]]; then
  echo "==> 4/4 Install to ~/Library/Audio/Plug-Ins/VST3"
  USER_VST3="$HOME/Library/Audio/Plug-Ins/VST3"
  mkdir -p "$USER_VST3"
  rm -rf "$USER_VST3/$DISPLAY_NAME.vst3"
  ditto "$BUNDLE" "$USER_VST3/$DISPLAY_NAME.vst3"
  echo "Installed: $USER_VST3/$DISPLAY_NAME.vst3"
else
  echo "==> 4/4 Skipping install (--no-install)"
fi

echo "VST3 ready: $BUNDLE"
