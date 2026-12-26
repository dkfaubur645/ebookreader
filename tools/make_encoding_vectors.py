#!/usr/bin/env python3
"""Generate independent codec vectors from Python's stdlib codecs."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "tests" / "encoding-vectors.json"
OUT.parent.mkdir(parents=True, exist_ok=True)

samples = [
    "Hello, world! 123\nSecond line",
    "汉字测试：你好，世界。ABCDEFG",
    "日本語のテスト、カタカナ、ひらがな",
    "CJK ext 㐀 ䷿ ǹ",
    "Emoji 😀🚀 and rare 𠀀",
    "混合 mixed 中文 😀 𠀀 㐀 € — “引号”",
]
vectors = []
for text in samples:
    for enc in ["utf-8", "gbk", "gb18030", "utf-16le", "utf-16be"]:
        try:
            data = text.encode(enc)
        except UnicodeEncodeError:
            continue
        vectors.append({"text": text, "encoding": enc, "bytes": data.hex()})
# CP936 euro is a single byte alias in our table, not exposed by Python's gbk.
vectors.append({"text": "€", "encoding": "gbk", "bytes": "80"})
vectors.append({"text": "€", "encoding": "gb18030", "bytes": "a2e3"})

unencodable = "A😀B𠀀C€D"
# Build expected GBK bytes explicitly from our documented policy using the
# Python GBK codec for ordinary characters.
def gbk_policy_bytes(policy: str) -> str:
    out = bytearray()
    for ch in unencodable:
        if ch == "€":
            out.extend(b"\x80")
            continue
        try:
            out.extend(ch.encode("gbk"))
        except UnicodeEncodeError:
            if policy == "replace":
                out.extend(b"?")
            elif policy == "error":
                return "ERROR"
    return out.hex()
gbk_policy = {p: gbk_policy_bytes(p) for p in ["replace", "skip", "error"]}

OUT.write_text(json.dumps({"vectors": vectors, "gbkPolicy": gbk_policy}, ensure_ascii=False,
                          indent=2) + "\n", encoding="utf-8")
print("wrote", OUT, "vectors", len(vectors))
