"""Assemble the two verified CI products into the user-facing bundle."""
import hashlib
import os
from pathlib import Path
import shutil

destination = Path("GlassLedger-Release")
destination.mkdir()
records = []
for platform, filename in (
    ("windows", "GlassLedger-Setup.exe"),
    ("android", "GlassLedger.apk"),
):
    folder = Path("release") / platform
    source = folder / filename
    record = (folder / f"{platform}-verification.txt").read_text(encoding="utf-8-sig")
    with source.open("rb") as artifact:
        digest = hashlib.file_digest(artifact, "sha256").hexdigest()
    if f"{filename} SHA-256 {digest}" not in record.splitlines():
        raise RuntimeError(f"{filename} does not match its verification record.")
    shutil.copyfile(source, destination / filename)
    records.append(record.strip())

shutil.copyfile("installer/README-INSTALLATION.txt", destination / "README-INSTALLATION.txt")
shutil.copyfile("installer/RELEASE-NOTES.txt", destination / "RELEASE-NOTES.txt")
run_url = f"{os.environ['GITHUB_SERVER_URL']}/{os.environ['GITHUB_REPOSITORY']}/actions/runs/{os.environ['GITHUB_RUN_ID']}"
verification = [f"Workflow run {run_url}", f"Git commit {os.environ['GITHUB_SHA']}", *records]
(destination / "BUILD-VERIFICATION.txt").write_text("\n\n".join(verification) + "\n", encoding="utf-8")
