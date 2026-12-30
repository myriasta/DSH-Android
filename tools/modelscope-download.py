"""Prefill the existing native build cache using verified mirror downloads."""
import base64
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys

work = Path(os.environ["WORK"])
base = work.parent


def matches(path, algorithm, digest):
    if not path.is_file():
        return False
    h = hashlib.new(algorithm)
    with path.open("rb") as src:
        for chunk in iter(lambda: src.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest() == digest


def fetch(path, algorithm, digest, urls):
    if matches(path, algorithm, digest):
        print("Verified cached", path.name, flush=True)
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    part = path.with_name(path.name + ".part")
    for url in urls:
        print("Downloading", url, flush=True)
        cmd = ["curl", "-fL", "--connect-timeout", "10", "--speed-limit", "32768",
               "--speed-time", "45", "--retry", "1", "-o", str(part), url]
        if subprocess.run(cmd).returncode:
            continue
        if matches(part, algorithm, digest):
            part.replace(path)
            return
        print("Checksum mismatch for", url, file=sys.stderr)
    sys.exit(f"No verified download for {path.name}")


def native():
    # Match native/build.sh's cache layout and its pinned input versions.
    build = work / "build-x86_64"
    pins = dict(re.findall(r"^([A-Z_0-9]+)=([\w.-]+)", Path("native/build.sh").read_text(), re.M))
    version = pins["NODE_VERSION"]
    name = f"node-v{version}.tar.xz"
    fetch(build / "src" / name, "sha256", pins["NODE_SHA256"],
          [f"{root}/v{version}/{name}" for root in (
              "https://mirrors.tuna.tsinghua.edu.cn/nodejs-release",
              "https://npmmirror.com/mirrors/node", "https://nodejs.org/dist")])
    packages = json.loads(Path("js/engine/package-lock.json").read_text())["packages"]
    for module, pin in [("node-pty", "NODE_PTY_VERSION"), ("node-addon-api", "NAA_PTY_VERSION"),
                        ("@deepseek-ai/node-addon-system", "NODE_ADDON_SYSTEM_VERSION")]:
        entry = packages["node_modules/" + module]
        if entry["version"] != pins[pin]:
            sys.exit(f"Native pin differs from package-lock.json for {module}")
        algorithm, integrity = entry["integrity"].split("-", 1)
        name = f"{module.split('/')[-1]}-{entry['version']}.tgz"
        fetch(build / "addon-build/dl" / name, algorithm, base64.b64decode(integrity).hex(),
              [f"https://{host}/{module}/-/{name}" for host in (
                  "registry.npmmirror.com", "registry.npmjs.org")])


if __name__ == "__main__":
    task = sys.argv[1]
    if task == "rustup":
        suffix = "rustup/archive/1.28.2/x86_64-unknown-linux-gnu/rustup-init"
        fetch(base / "rustup-init", "sha256",
              "20a06e644b0d9bd2fbdbfd52d42540bdde820ea7df86e92e533c073da0cdd43c",
              [f"{root}/{suffix}" for root in ("https://mirrors.tuna.tsinghua.edu.cn/rustup",
                                              "https://rsproxy.cn", "https://static.rust-lang.org")])
    elif task == "ndk":
        name = "android-ndk-r29-linux.zip"
        fetch(base / name, "sha1", "87e2bb7e9be5d6a1c6cdf5ec40dd4e0c6d07c30b",
              [f"{root}/{name}" for root in ("https://mirrors.cloud.tencent.com/AndroidSDK",
                                           "https://dl.google.cn/android/repository",
                                           "https://dl.google.com/android/repository")])
    elif task == "native":
        native()
    else:
        sys.exit("Expected rustup, ndk or native")
