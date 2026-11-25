"""Install the official, version-pinned Flutter SDK on a CI runner."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
from urllib.request import urlopen

VERSION = "3.50.1"


def main():
    platform = "windows" if sys.platform == "win32" else "linux"
    suffix = ".zip" if platform == "windows" else ".tar.xz"
    name = f"flutter_{platform}_{VERSION}-stable{suffix}"
    root = Path(os.environ["RUNNER_TEMP"])
    archive = root / name
    manifest_url = f"https://storage.googleapis.com/flutter_infra_release/releases/releases_{platform}.json"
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
    print(f"Verified Flutter {VERSION} SDK ({platform}, x64).")


if __name__ == "__main__":
    main()
