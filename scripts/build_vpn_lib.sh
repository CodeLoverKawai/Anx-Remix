#!/bin/bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VPN_DIR="$REPO_DIR/native/anx_vpn"

BUILD_LINUX=true
BUILD_ANDROID=true

for arg in "$@"; do
  case "$arg" in
    --linux-only)   BUILD_ANDROID=false ;;
    --android-only) BUILD_LINUX=false ;;
    -h|--help)
      echo "Usage: $0 [--linux-only] [--android-only]"
      exit 0
      ;;
  esac
done

echo "=== [anx_vpn] Syncing Go modules ==="
(cd "$VPN_DIR" && go mod tidy)

if [ "$BUILD_LINUX" = true ]; then
  echo "=== [anx_vpn] Building Linux x86_64 shared library ==="
  OUT_LINUX="$REPO_DIR/linux/libs/x86_64/libanx_vpn.so"
  mkdir -p "$(dirname "$OUT_LINUX")"
  (
    cd "$VPN_DIR"
    CGO_ENABLED=1 GOOS=linux GOARCH=amd64 \
      go build -buildmode=c-shared -ldflags="-s -w" -o "$OUT_LINUX" .
  )
  rm -f "${OUT_LINUX%.so}.h"
  ls -lh "$OUT_LINUX"
fi

if [ "$BUILD_ANDROID" = true ]; then
  # Locate Android NDK
  NDK_DIR="${ANDROID_NDK_HOME:-}"
  if [ -z "$NDK_DIR" ] && [ -d "$HOME/Android/Sdk/ndk" ]; then
    NDK_DIR="$(ls -1d "$HOME/Android/Sdk/ndk/"* 2>/dev/null | sort -V | tail -n 1)"
  fi
  if [ -z "$NDK_DIR" ] || [ ! -d "$NDK_DIR/toolchains/llvm/prebuilt/linux-x86_64/bin" ]; then
    echo "WARNING: Android NDK not found. Skipping Android libanx_vpn.so build."
    exit 0
  fi

  TOOLCHAIN="$NDK_DIR/toolchains/llvm/prebuilt/linux-x86_64/bin"
  API_LEVEL=24

  build_android_abi() {
    local abi="$1"
    local goarch="$2"
    local cc="$3"
    local extra_env="$4"
    local out="$REPO_DIR/android/app/src/main/jniLibs/$abi/libanx_vpn.so"
    mkdir -p "$(dirname "$out")"
    echo "=== [anx_vpn] Building Android $abi ($goarch) ==="
    (
      cd "$VPN_DIR"
      # shellcheck disable=SC2086
      env CGO_ENABLED=1 GOOS=android GOARCH="$goarch" CC="$TOOLCHAIN/$cc" $extra_env \
        go build -buildmode=c-shared -ldflags="-s -w" -o "$out" .
    )
    rm -f "${out%.so}.h"
    ls -lh "$out"
  }

  build_android_abi "arm64-v8a"   "arm64" "aarch64-linux-android${API_LEVEL}-clang" ""
  build_android_abi "armeabi-v7a" "arm"   "armv7a-linux-androideabi${API_LEVEL}-clang" "GOARM=7"
  build_android_abi "x86_64"      "amd64" "x86_64-linux-android${API_LEVEL}-clang" ""
fi

echo "=== [anx_vpn] Done! ==="
