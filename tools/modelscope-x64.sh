#!/usr/bin/env bash
# Run as root inside a ModelScope Ubuntu 22.04 x64 CPU container.
set -euo pipefail
cd "$(dirname "$0")/.."
export ABI=x86_64 JOBS="${JOBS:-8}"
export CARGO_BUILD_JOBS="$JOBS"
base="${DSH_LOCAL:-/var/tmp/dsh-x64}"
dest="${DSH_OUTPUT:-/mnt/workspace/dsh-x64}"
mkdir -p "$base" "$dest"
exec 9>"$base/build.lock"
flock -n 9 || { echo 'Another build is running.' >&2; exit 1; }
exec > >(tee -a "$dest/build.log") 2>&1
echo "Starting $(date -Is), jobs=$JOBS"
export WORK="$base/$(native/prebuilt.sh key)"
export NDK="$base/android-ndk-r29"
export CCACHE_DIR="$base/ccache" CCACHE_MAXSIZE=10G
export CARGO_TARGET_DIR="$base/cargo-target"
export PATH="/usr/lib/llvm-19/bin:$HOME/.cargo/bin:$PATH"
export DEBIAN_FRONTEND=noninteractive
if [[ ! -f "$base/apt-ready" ]]; then
  apt-get update
  apt-get install -y ca-certificates curl gnupg build-essential python3 git ninja-build patch xz-utils unzip ccache
  llvm_packages=(clang-19 llvm-19 lld-19)
  # apt-cache show can succeed even when a package has no install candidate.
  if ! apt-get -s install "${llvm_packages[@]}" >/dev/null 2>&1; then
    echo "Enabling the LLVM 19 repository for Ubuntu 22.04..."
    curl -fsSL --retry 3 https://apt.llvm.org/llvm-snapshot.gpg.key -o "$base/llvm.asc"
    gpg --show-keys --with-colons "$base/llvm.asc" | grep -F '6084F3CF814B57C1CF12EFD515CF4D18AF4F7421'
    install -m644 "$base/llvm.asc" /usr/share/keyrings/dsh-llvm.asc
    echo 'deb [signed-by=/usr/share/keyrings/dsh-llvm.asc] https://apt.llvm.org/jammy/ llvm-toolchain-jammy-19 main' > /etc/apt/sources.list.d/dsh-llvm.list
    apt-get -o Dir::Etc::sourcelist=/etc/apt/sources.list.d/dsh-llvm.list \
      -o Dir::Etc::sourceparts=- -o APT::Get::List-Cleanup=0 \
      -o APT::Update::Error-Mode=any update
  fi
  apt-get install -y "${llvm_packages[@]}"
  touch "$base/apt-ready"
fi
if ! command -v rustup >/dev/null; then
  curl -fsSL --retry 3 https://sh.rustup.rs -o "$base/rustup.sh"
  sh "$base/rustup.sh" -y --profile minimal --no-modify-path
fi
if [[ ! -f "$base/ndk-ready" ]]; then
  archive="$base/android-ndk-r29-linux.zip"
  curl -fL --retry 3 -o "$archive" https://dl.google.com/android/repository/android-ndk-r29-linux.zip
  echo "87e2bb7e9be5d6a1c6cdf5ec40dd4e0c6d07c30b  $archive" | sha1sum -c -
  unzip -qo "$archive" -d "$base"
  touch "$base/ndk-ready"
fi
native/build-x86_64.sh
archive="$(native/prebuilt.sh package)"
cp "$archive" "$dest/"
echo "Done: $dest/${archive##*/}"
