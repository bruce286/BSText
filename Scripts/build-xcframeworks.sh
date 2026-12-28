#!/usr/bin/env bash
set -euo pipefail

# Build BSText 3.0 XCFrameworks from the single source of truth (Package.swift).
# Usage:
#   ./Scripts/build-xcframeworks.sh --smoke   # Fast iOS Simulator library-evolution smoke check
#   ./Scripts/build-xcframeworks.sh           # Full device + simulator archives, XCFrameworks & SHA-256
#   ./Scripts/build-xcframeworks.sh --clean   # Remove .build/xcframeworks artifacts

OUTPUT_DIR=".build/xcframeworks"
MODE="full"

for arg in "$@"; do
  case "$arg" in
    --smoke)
      MODE="smoke"
      ;;
    --clean)
      rm -rf "$OUTPUT_DIR"
      echo "Cleaned $OUTPUT_DIR"
      exit 0
      ;;
    -h|--help)
      sed -n '3,8p' "$0"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

PRODUCTS=(
  "BSTextCore"
  "BSTextRender"
  "BSTextEditor"
  "BSTextSwiftUI"
  "BSText"
)

rm -rf "$OUTPUT_DIR"
mkdir -p "$OUTPUT_DIR"

if [[ "$MODE" == "smoke" ]]; then
  echo "==> Running XCFramework library-evolution smoke build (iOS Simulator)..."
  for scheme in "${PRODUCTS[@]}"; do
    echo "--> Building scheme: $scheme"
    xcodebuild build \
      -scheme "$scheme" \
      -destination "generic/platform=iOS Simulator" \
      -derivedDataPath "$OUTPUT_DIR/derived-$scheme" \
      BUILD_LIBRARY_FOR_DISTRIBUTION=YES \
      SKIP_INSTALL=NO \
      CODE_SIGNING_ALLOWED=NO \
      >/dev/null
  done
  echo "==> Smoke build succeeded for: ${PRODUCTS[*]}"
  echo "    (Run './Scripts/build-xcframeworks.sh --clean' to remove temporary outputs.)"
  exit 0
fi

echo "==> Building full XCFrameworks (iOS Device + iOS Simulator)..."
for scheme in "${PRODUCTS[@]}"; do
  IOS_ARCHIVE="$OUTPUT_DIR/${scheme}-ios.xcarchive"
  SIM_ARCHIVE="$OUTPUT_DIR/${scheme}-sim.xcarchive"
  XCF_PATH="$OUTPUT_DIR/${scheme}.xcframework"

  echo "--> Archiving $scheme (iOS Device)..."
  xcodebuild archive \
    -scheme "$scheme" \
    -destination "generic/platform=iOS" \
    -archivePath "$IOS_ARCHIVE" \
    BUILD_LIBRARY_FOR_DISTRIBUTION=YES \
    SKIP_INSTALL=NO \
    CODE_SIGNING_ALLOWED=NO \
    >/dev/null

  echo "--> Archiving $scheme (iOS Simulator)..."
  xcodebuild archive \
    -scheme "$scheme" \
    -destination "generic/platform=iOS Simulator" \
    -archivePath "$SIM_ARCHIVE" \
    BUILD_LIBRARY_FOR_DISTRIBUTION=YES \
    SKIP_INSTALL=NO \
    CODE_SIGNING_ALLOWED=NO \
    >/dev/null

  IOS_FW="$IOS_ARCHIVE/Products/usr/local/lib/${scheme}.framework"
  SIM_FW="$SIM_ARCHIVE/Products/usr/local/lib/${scheme}.framework"
  if [[ ! -d "$IOS_FW" ]]; then
    IOS_FW="$(find "$IOS_ARCHIVE/Products" -maxdepth 4 -name "${scheme}.framework" -type d | head -n 1)"
  fi
  if [[ ! -d "$SIM_FW" ]]; then
    SIM_FW="$(find "$SIM_ARCHIVE/Products" -maxdepth 4 -name "${scheme}.framework" -type d | head -n 1)"
  fi
  if [[ -z "$IOS_FW" || -z "$SIM_FW" ]]; then
    echo "error: Could not locate ${scheme}.framework in archives" >&2
    exit 1
  fi

  xcodebuild -create-xcframework \
    -framework "$IOS_FW" \
    -framework "$SIM_FW" \
    -output "$XCF_PATH"

  (
    cd "$OUTPUT_DIR"
    zip -rq "${scheme}.xcframework.zip" "${scheme}.xcframework"
    shasum -a 256 "${scheme}.xcframework.zip" > "${scheme}.xcframework.zip.sha256"
  )
done

echo "==> XCFrameworks and SHA-256 checksums generated under $OUTPUT_DIR"
