#!/bin/bash
# Builds the web demo on Vercel (used by vercel.json). Vercel's build image
# (Amazon Linux 2023) has no Flutter, so this installs the pinned version,
# then builds build/web, which Vercel serves. See docs/00-development.md §9.
set -euo pipefail

FLUTTER_VERSION=3.47.9   # same pin as pubspec.yaml (3.47.x); don't move to 3.48+
SDK="$PWD/.flutter-sdk"

# Flutter's first run unpacks the Dart SDK with unzip.
if ! command -v unzip >/dev/null 2>&1; then
  dnf install -y unzip >/dev/null
fi

if [ ! -x "$SDK/bin/flutter" ]; then
  git clone --depth 1 --branch "$FLUTTER_VERSION" \
    https://github.com/flutter/flutter.git "$SDK"
fi
export PATH="$SDK/bin:$PATH"

flutter --disable-analytics >/dev/null
flutter --version
flutter pub get
flutter build web --release --no-wasm-dry-run
