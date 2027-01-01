#!/usr/bin/env bash
# Builds the Rust native library + CLI and stages the macOS dylib for Flutter.
# This script never launches the application or opens audio devices.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TARGET_DIR="${CARGO_TARGET_DIR:-$ROOT/native/target}"

# Xcode 27's linker emits a dylib dyld rejects ("mis-aligned LINKEDIT string
# pool") for Rust cdylibs; link host builds with Command Line Tools when present.
if [[ "$(uname -s)" == "Darwin" && -d /Library/Developer/CommandLineTools ]]; then
  export DEVELOPER_DIR="${DEVELOPER_DIR:-/Library/Developer/CommandLineTools}"
fi

cargo build --release --manifest-path "$ROOT/native/Cargo.toml" -p sampler-ffi -p sampler-cli

if [[ ! -f "$ROOT/content/factory_pack/manifest.json" ]]; then
  "$TARGET_DIR/release/sampler-cli" pack \
    --raw "$ROOT/Medieval sounds" \
    --out "$ROOT/content/factory_pack"
fi

if [[ "$(uname -s)" == "Darwin" && -f "$TARGET_DIR/release/libsampler_ffi.dylib" ]]; then
  mkdir -p "$ROOT/apps/sampler/macos/Frameworks"
  cp "$TARGET_DIR/release/libsampler_ffi.dylib" "$ROOT/apps/sampler/macos/Frameworks/"
  echo "Staged $ROOT/apps/sampler/macos/Frameworks/libsampler_ffi.dylib"
fi

echo "Native build complete: $TARGET_DIR/release"
