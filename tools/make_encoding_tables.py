#!/usr/bin/env python3
"""Build compact pure-ArkTS lookup tables from Python's stdlib codecs.

The app does not rely on platform TextEncoder/TextDecoder for legacy CJK
encodings. Three rawfile assets are generated:
  unicode_to_gbk.bin     65536 little-endian uint16, UTF-16 code unit -> GBK code
  gbk_to_unicode.bin     65536 little-endian uint16, GBK code -> UTF-16 code unit
  gb18030_ranges.json    contiguous code-point ranges mapped to linear 4-byte index
"""
from __future__ import annotations

import json
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "entry" / "src" / "main" / "resources" / "rawfile"
OUT.mkdir(parents=True, exist_ok=True)

encode = [0] * 65536
decode = [0] * 65536
encode_18030 = [0] * 65536
decode_18030 = [0] * 65536
for cp in range(0x10000):
    if 0xD800 <= cp <= 0xDFFF:
        continue
    try:
        encoded = chr(cp).encode("gbk")
    except UnicodeEncodeError:
        continue
    if len(encoded) == 1:
        code = encoded[0]
    elif len(encoded) == 2:
        code = (encoded[0] << 8) | encoded[1]
    else:
        continue
    encode[cp] = code
    if code != 0 and decode[code] == 0:
        decode[code] = cp
# CP936/Windows-936 maps the euro sign to the single byte 0x80. Python's
# stdlib gbk codec omits that alias, so add it explicitly for GBK/GB18030
# decoding while leaving the Unicode four-byte mapping to the range table.
encode[0x20AC] = 0x80
decode[0x80] = 0x20AC
# GB18030 has 2,149 additional two-byte mappings (CJK extensions and others)
# beyond GBK. Keep a dedicated table so 2-byte and 4-byte decoding is lossless.
for cp in range(0x10000):
    if 0xD800 <= cp <= 0xDFFF:
        continue
    try:
        encoded = chr(cp).encode("gb18030")
    except UnicodeEncodeError:
        continue
    if len(encoded) == 2:
        code = (encoded[0] << 8) | encoded[1]
        encode_18030[cp] = code
        decode_18030[code] = cp
# Preserve literal NUL handling separately in codec; ASCII is handled directly.
range_items = []
current = None
for cp in range(0x110000):
    if 0xD800 <= cp <= 0xDFFF:
        continue
    encoded = chr(cp).encode("gb18030")
    if len(encoded) != 4:
        continue
    b0, b1, b2, b3 = encoded
    index = (((b0 - 0x81) * 10 + (b1 - 0x30)) * 1260 + (b2 - 0x81) * 10 + (b3 - 0x30))
    if current is not None and cp == current["to"] + 1 and index == current["base"] + (cp - current["from"]):
        current["to"] = cp
    else:
        if current is not None:
            range_items.append(current)
        current = {"from": cp, "to": cp, "base": index}
if current is not None:
    range_items.append(current)
(OUT / "unicode_to_gbk.bin").write_bytes(struct.pack("<65536H", *encode))
(OUT / "gbk_to_unicode.bin").write_bytes(struct.pack("<65536H", *decode))
(OUT / "unicode_to_gb18030_2.bin").write_bytes(struct.pack("<65536H", *encode_18030))
(OUT / "gb18030_2_to_unicode.bin").write_bytes(struct.pack("<65536H", *decode_18030))
(OUT / "gb18030_ranges.json").write_text(
    json.dumps({"ranges": range_items}, separators=(",", ":")) + "\n", encoding="utf-8"
)
report = {
    "gbk_encodable_bmp": sum(1 for value in encode if value != 0),
    "gbk_decodable_codes": sum(1 for value in decode if value != 0),
    "gb18030_2byte_encodable_bmp": sum(1 for value in encode_18030 if value != 0),
    "gb18030_four_byte_ranges": len(range_items),
    "files": {
        name: (OUT / name).stat().st_size
        for name in (
            "unicode_to_gbk.bin",
            "gbk_to_unicode.bin",
            "unicode_to_gb18030_2.bin",
            "gb18030_2_to_unicode.bin",
            "gb18030_ranges.json",
        )
    },
    "spot_checks": {
        "gbk_han": {"char": "汉", "hex": chr(0x6C49).encode("gbk").hex()},
        "gb18030_emoji": {"char": "😀", "hex": "😀".encode("gb18030").hex()},
        "gb18030_2byte_extra": {"char": chr(0x1F9), "hex": chr(0x1F9).encode("gb18030").hex()},
        "gbk_euro": {"char": "€", "hex": "80", "note": "CP936 single-byte alias added explicitly"},
        "gb18030_euro": {"char": "€", "hex": "€".encode("gb18030").hex()},
    },
}
(ROOT / "docs" / "ENCODING_TABLES_REPORT.json").write_text(
    json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
)
print(json.dumps(report, ensure_ascii=False, indent=2))
