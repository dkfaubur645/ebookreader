#!/usr/bin/env python3
"""Package source/docs/tests and the final HAP into a convenient zip."""
from __future__ import annotations

import hashlib
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "dist" / "ebookreader-project-source-and-hap.zip"
EXCLUDE_DIRS = {
    ".git", ".toolchain", ".hvigor", "oh_modules", "node_modules", "build", "__pycache__",
}
EXCLUDE_PREFIXES = ("entry/build/",)


def included(path: Path) -> bool:
    rel = path.relative_to(ROOT).as_posix()
    if any(part in EXCLUDE_DIRS for part in path.relative_to(ROOT).parts):
        return False
    if rel.startswith(EXCLUDE_PREFIXES):
        return False
    if rel == "dist" or rel.startswith("dist/"):
        # Include only the final HAP, not this archive or checksum files.
        return rel == "dist/ebookreader-entry-default-unsigned.hap"
    return path.is_file()


def main() -> None:
    files = []
    for path in ROOT.rglob("*"):
        if included(path):
            files.append(path)
    files.sort(key=lambda p: p.relative_to(ROOT).as_posix())
    OUT.parent.mkdir(exist_ok=True)
    if OUT.exists():
        OUT.unlink()
    with zipfile.ZipFile(OUT, "w", zipfile.ZIP_DEFLATED, compresslevel=7) as archive:
        for path in files:
            archive.write(path, path.relative_to(ROOT).as_posix())
    print(f"wrote {OUT} entries={len(files)} bytes={OUT.stat().st_size}")


if __name__ == "__main__":
    main()
