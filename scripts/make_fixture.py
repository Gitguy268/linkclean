"""Write Tests/fixtures/parity.json: token ids and INT8 probabilities from Python for every
parameter of browser-guard's hand-written URLs. The Swift tests must reproduce them.

    python scripts/make_fixture.py path/to/browser-guard   # in browser-guard's Python environment
"""
import json, sys
from pathlib import Path
from urllib.parse import urlsplit

import numpy as np
import onnxruntime as ort
from transformers import AutoTokenizer

BG = Path(sys.argv[1]).resolve()
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(BG))
from train import url_ids  # noqa: E402  the encoding the model was trained on

model = ROOT / "Vendor/url_cleaner"
tok = AutoTokenizer.from_pretrained(BG / "models/url_cleaner")
sess = ort.InferenceSession(str(model / "url_cleaner_int8.onnx"), providers=["CPUExecutionProvider"])

urls = [json.loads(l)["url"] for f in ("real_urls_dev.jsonl", "real_urls_test.jsonl") for l in open(BG / "data" / f)]
urls += [r["text"] for r in json.load(open(BG / "js/fixtures/parity.json"))["url"]]
urls += [  # tokenizer edge cases: non-ASCII, emoji, long values, an empty value, a key without "="
    "https://例え.テスト/パス/ページ?q=日本語&utm_source=nieuwsbrief",
    "https://www.example.com/zoek?q=caf%C3%A9+cr%C3%A8me&ref=😀&flag&empty=",
    "https://shop.example.com/c/laptops?sort=price_asc&gclid=" + "Cj0KCQiA4ZqrBhD7ARIsAH4" * 12,
]

rows = []
for url in urls:
    pairs = [p for p in urlsplit(url).query.split("&") if p]
    for p in pairs:
        key, _, value = p.partition("=")
        ids = url_ids(tok, f"[URL] {url[:200]} [PARAM] {key}={value[:60]}", 128)
        lg = sess.run(None, {"input_ids": np.array([ids]), "attention_mask": np.ones((1, len(ids)), dtype=np.int64)})[0][0]
        rows.append({"url": url, "key": key, "value": value, "ids": ids, "prob": round(float(1 / (1 + np.exp(lg[0] - lg[1]))), 6)})

out = ROOT / "Tests/fixtures/parity.json"
out.write_text("[\n" + ",\n".join(json.dumps(r, ensure_ascii=False) for r in rows) + "\n]\n")
print(f"{len(rows)} rows from {len(urls)} URLs → {out}")
