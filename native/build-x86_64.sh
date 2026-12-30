#!/usr/bin/env bash
# Build Android x86_64 ripgrep and Node with the same NDK and minimum API.
set -euo pipefail
cd "$(dirname "$0")"
export ABI=x86_64 API=29
: "${WORK:?Set WORK to an absolute build directory}" "${NDK:?Set NDK to Android NDK r29}"
export OUT="$WORK/out/$ABI"
bin="$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin"
target=x86_64-linux-android
rustup target add "$target"
export CARGO_TARGET_X86_64_LINUX_ANDROID_LINKER="$bin/$target$API-clang"
export CC_x86_64_linux_android="$CARGO_TARGET_X86_64_LINUX_ANDROID_LINKER"
export AR_x86_64_linux_android="$bin/llvm-ar"
export CARGO_TARGET_X86_64_LINUX_ANDROID_RUSTFLAGS="-C link-arg=-Wl,-z,max-page-size=16384"
cargo install --locked --version 14.1.1 --target "$target" --root "$WORK/rg" ripgrep
./build.sh
install -m755 "$WORK/rg/bin/rg" "$OUT/librg.so"
./prebuilt.sh stage
