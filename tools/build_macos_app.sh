#!/usr/bin/env bash
# Builds a standalone macOS .app bundle without requiring full Xcode.
# Uses Flutter's macOS engine artifacts + `flutter assemble` for the Dart AOT
# App.framework, compiles a small Swift runner with Command Line Tools and
# ad-hoc signs the resulting bundle. It never launches the app.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_SRC="$ROOT/apps/sampler"
DIST="$ROOT/dist"
APP_NAME="Noel Sampler"
APP="$DIST/$APP_NAME.app"
BUNDLE_ID="app.noel.sampler"
BUILD="$APP_SRC/build/macos/Build/Products/Release"

if command -v flutter >/dev/null 2>&1; then
  FLUTTER="$(command -v flutter)"
elif [[ -x "/Users/eloy/development/flutter/bin/flutter" ]]; then
  FLUTTER="/Users/eloy/development/flutter/bin/flutter"
else
  echo "flutter not found in PATH" >&2
  exit 1
fi
export PATH="$(dirname "$FLUTTER"):$PATH"

echo "==> 1/6 Native Rust library + factory pack"
"$ROOT/tools/build_native.sh"

echo "==> 2/6 Flutter release AOT + assets (flutter assemble)"
cd "$APP_SRC"
"$FLUTTER" pub get >/dev/null
rm -rf "$BUILD"
"$FLUTTER" assemble \
  --output=build/macos/Build/Products/Release \
  -dTargetPlatform=darwin \
  -dBuildMode=release \
  -dDarwinArchs=arm64 \
  release_macos_bundle_flutter_assets

echo "==> 3/6 Assemble .app bundle"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Frameworks" "$APP/Contents/Resources"
ditto "$BUILD/FlutterMacOS.framework" "$APP/Contents/Frameworks/FlutterMacOS.framework"
ditto "$BUILD/App.framework" "$APP/Contents/Frameworks/App.framework"
cp "$ROOT/native/target/release/libsampler_ffi.dylib" "$APP/Contents/Frameworks/libsampler_ffi.dylib"
ditto "$ROOT/content/factory_pack" "$APP/Contents/Resources/factory_pack"

echo "==> 4/6 Compile Swift runner (arm64, macOS 12+)"
xcrun swiftc -O -target arm64-apple-macos12.0 \
  -F "$BUILD" \
  -framework FlutterMacOS -framework Cocoa \
  -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
  -o "$APP/Contents/MacOS/NoelSampler" \
  "$ROOT/tools/macos_app/main.swift"

echo "==> 5/6 Info.plist, icon, resources"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleDisplayName</key>
  <string>$APP_NAME</string>
  <key>CFBundleExecutable</key>
  <string>NoelSampler</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>$APP_NAME</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>0.1.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSApplicationCategoryType</key>
  <string>public.app-category.music</string>
  <key>LSMinimumSystemVersion</key>
  <string>12.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSHumanReadableCopyright</key>
  <string>Noel Sampler Phase 0</string>
  <key>NSMicrophoneUsageDescription</key>
  <string>Noel Sampler uses the microphone to record samples onto pads.</string>
  <key>NSBluetoothAlwaysUsageDescription</key>
  <string>Noel Sampler can connect to Bluetooth MIDI devices.</string>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
  <key>NSSupportsAutomaticGraphicsSwitching</key>
  <true/>
</dict>
</plist>
PLIST
printf 'APPL????' > "$APP/Contents/PkgInfo"

ICON_OUT="$APP_SRC/build/AppIcon.icns"
if [[ ! -f "$ICON_OUT" ]]; then
  xcrun swift "$ROOT/tools/macos_app/make_icon.swift" "$ICON_OUT" "$ROOT" >/dev/null
fi
cp "$ICON_OUT" "$APP/Contents/Resources/AppIcon.icns"

echo "==> 6/6 Ad-hoc code signing"
codesign --force --sign - "$APP/Contents/Frameworks/libsampler_ffi.dylib"
codesign --force --sign - "$APP/Contents/Frameworks/App.framework"
codesign --force --sign - "$APP/Contents/Frameworks/FlutterMacOS.framework"
codesign --force --sign - "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"

# Register the refreshed bundle with LaunchServices and bump mtime so Finder,
# Dock and the app switcher pick up a rebuilt icon instead of a cached one.
touch "$APP"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP" >/dev/null 2>&1 || true

echo "Built: $APP"
du -sh "$APP"
