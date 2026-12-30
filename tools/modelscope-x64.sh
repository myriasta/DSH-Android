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
export DEBIAN_FRONTEND=noninteractive

# Leave the container's Ubuntu repositories (including internal Aliyun) intact.
llvm_list=/etc/apt/sources.list.d/dsh-llvm.list
llvm_url=https://mirrors.tuna.tsinghua.edu.cn/llvm-apt
if [[ -f "$llvm_list" ]]; then
  sed -i "s|https://apt.llvm.org/jammy/|$llvm_url/jammy/|g" "$llvm_list"
fi
if [[ ! -f "$base/apt-ready" ]]; then
  apt-get update
  apt-get install -y ca-certificates curl gnupg build-essential python3 git ninja-build patch xz-utils unzip ccache
  llvm_packages=(clang-19 llvm-19 lld-19)
  if ! apt-get -s install "${llvm_packages[@]}" >/dev/null 2>&1; then
    key=/usr/share/keyrings/dsh-llvm.asc
    if [[ ! -s "$key" ]]; then
      for origin in "$llvm_url" https://apt.llvm.org; do
        if curl -fsSL --connect-timeout 8 --max-time 30 "$origin/llvm-snapshot.gpg.key" -o "$base/llvm.asc" &&
           gpg --show-keys --with-colons "$base/llvm.asc" | grep -F '6084F3CF814B57C1CF12EFD515CF4D18AF4F7421'; then
          install -m644 "$base/llvm.asc" "$key"
          break
        fi
      done
      [[ -s "$key" ]] || { echo 'Cannot verify LLVM signing key' >&2; exit 1; }
    fi
    echo "deb [signed-by=$key] $llvm_url/jammy/ llvm-toolchain-jammy-19 main" > "$llvm_list"
    apt-get -o Dir::Etc::sourcelist="$llvm_list" -o Dir::Etc::sourceparts=- \
      -o APT::Get::List-Cleanup=0 -o APT::Update::Error-Mode=any update
  fi
  apt-get -o Acquire::Retries=3 -o Acquire::https::Timeout=30 install -y "${llvm_packages[@]}"
  touch "$base/apt-ready"
fi

# Use a project-local Cargo home so ~/.cargo/config.toml is never overwritten.
export CARGO_HOME="$base/cargo"
export PATH="/usr/lib/llvm-19/bin:$CARGO_HOME/bin:$HOME/.cargo/bin:$PATH"
mkdir -p "$CARGO_HOME"
cat > "$CARGO_HOME/config.toml" <<'TOML'
[source.crates-io]
replace-with = "rsproxy-sparse"
[source.rsproxy-sparse]
registry = "sparse+https://rsproxy.cn/index/"
TOML
export RUSTUP_TOOLCHAIN=stable
if ! command -v rustup >/dev/null; then
  python3 tools/modelscope-download.py rustup
  chmod +x "$base/rustup-init"
  "$base/rustup-init" -y --profile minimal --default-toolchain none --no-modify-path
fi
install_rust() {
  export RUSTUP_DIST_SERVER="$1" RUSTUP_UPDATE_ROOT="$1/rustup"
  echo "Rust toolchain mirror: $1"
  if ! rustup run stable rustc --version; then
    rustup toolchain install stable --profile minimal --no-self-update || return 1
  fi
  rustup target add x86_64-linux-android --toolchain stable
}
install_rust https://mirrors.tuna.tsinghua.edu.cn/rustup || install_rust https://rsproxy.cn

if [[ ! -f "$base/ndk-ready" ]]; then
  python3 tools/modelscope-download.py ndk
  unzip -qo "$base/android-ndk-r29-linux.zip" -d "$base"
  touch "$base/ndk-ready"
fi
python3 tools/modelscope-download.py native
native/build-x86_64.sh
archive="$(native/prebuilt.sh package)"
cp "$archive" "$dest/"
echo "Done: $dest/${archive##*/}"
