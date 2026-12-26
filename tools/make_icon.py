#!/usr/bin/env python3
"""Convert the supplied square icon into HarmonyOS single-layer icon PNGs.

The attachment is already square (608x608); it is resized proportionally with
Lanczos resampling. No crop, stretch, tint, placeholder, or generated art.
"""
from __future__ import annotations

import hashlib
import json
from pathlib import Path

from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "source" / "icon-attachment.jpg"
TARGETS = [
    ROOT / "entry" / "src" / "main" / "resources" / "base" / "media" / "app_icon.png",
    ROOT / "AppScope" / "resources" / "base" / "media" / "app_icon.png",
    ROOT / "entry" / "src" / "main" / "resources" / "base" / "media" / "startIcon.png",
]


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def main() -> None:
    if not SOURCE.is_file():
        raise SystemExit("source/icon-attachment.jpg is missing; refusing to use a placeholder")
    with Image.open(SOURCE) as original:
        assert original.size == (608, 608), f"unexpected source size: {original.size}"
        source_info = {
            "path": "source/icon-attachment.jpg",
            "format": original.format,
            "mode": original.mode,
            "size": list(original.size),
            "bytes": SOURCE.stat().st_size,
            "sha256": sha256(SOURCE),
        }
        picture = ImageOps.exif_transpose(original).convert("RGBA")
        resized = picture.resize((1024, 1024), Image.Resampling.LANCZOS)
    first_bytes = None
    for target in TARGETS:
        target.parent.mkdir(parents=True, exist_ok=True)
        resized.save(target, format="PNG", optimize=True)
        data = target.read_bytes()
        if first_bytes is None:
            first_bytes = data
        elif data != first_bytes:
            raise SystemExit(f"icon copies differ: {target}")
        print(f"wrote {target.relative_to(ROOT)} {len(data)} bytes sha256={sha256(target)}")
    with Image.open(TARGETS[0]) as result:
        report = {
            "source": source_info,
            "processing": "RGBA conversion; Lanczos proportional resize; source is already square, so no crop; no stretch; saved as PNG",
            "target": str(TARGETS[0].relative_to(ROOT)).replace("\\", "/"),
            "target_size": list(result.size),
            "target_format": result.format,
            "target_mode": result.mode,
            "target_bytes": TARGETS[0].stat().st_size,
            "target_sha256": sha256(TARGETS[0]),
            "copies": [str(item.relative_to(ROOT)).replace("\\", "/") for item in TARGETS],
        }
    report_path = ROOT / "docs" / "ICON_REPORT.json"
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
