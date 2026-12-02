"""Install the official, version-pinned Flutter SDK on a CI runner."""
import hashlib
import json
import os
from pathlib import Path
import platform
import subprocess
import sys
from urllib.request import urlopen

VERSION = "3.50.1"


def main():
    target = {"win32": "windows", "darwin": "macos", "linux": "linux"}[sys.platform]
    arch = "arm64" if platform.machine().lower() in {"arm64", "aarch64"} else "x64"
    suffix = ".zip" if target in {"windows", "macos"} else ".tar.xz"
    arch_suffix = "_arm64" if arch == "arm64" else ""
    name = f"flutter_{target}{arch_suffix}_{VERSION}-stable{suffix}"
    root = Path(os.environ["RUNNER_TEMP"])
    archive = root / name
    manifest_url = f"https://storage.googleapis.com/flutter_infra_release/releases/releases_{target}.json"
    with urlopen(manifest_url, timeout=60) as response:
        manifest = json.load(response)
    release = next(
        item for item in manifest["releases"]
        if item["channel"] == "stable" and item["version"] == VERSION
        and item["archive"].endswith(f"/{name}")
    )
    digest = hashlib.sha256()
    with urlopen(f'{manifest["base_url"]}/{release["archive"]}', timeout=120) as response:
        with archive.open("wb") as destination:
            for chunk in iter(lambda: response.read(1024 * 1024), b""):
                destination.write(chunk)
                digest.update(chunk)
    if digest.hexdigest() != release["sha256"].lower():
        raise RuntimeError("The Flutter archive did not match its published SHA-256.")
    mode = "-xf" if suffix == ".zip" else "-xJf"
    subprocess.run(["tar", mode, str(archive), "-C", str(root)], check=True)
    archive.unlink()
    sdk_bin = (root / "flutter" / "bin").resolve(strict=True)
    with open(os.environ["GITHUB_PATH"], "a", encoding="utf-8") as github_path:
        github_path.write(f"{sdk_bin}\n")
    print(f"Verified Flutter {VERSION} SDK ({target}, {arch}).")


if __name__ == "__main__":
    main()
