<div align="center">

<img src="assets/icon.svg" width="96" alt="">

# LinkClean

Copy a link. The trackers go, the link stays.

[Website](https://gitguy268.github.io/linkclean/) · [Install](#install) · [How it works](#how-it-works) · [Results](#results) · [Limits](#limits)

![licence](https://img.shields.io/badge/licence-MIT-blue) ![macOS](https://img.shields.io/badge/macOS-14%2B%2C%20Apple%20silicon-lightgrey) ![model](https://img.shields.io/badge/model-browser--guard%20url__cleaner-0a7c5e) ![ci](https://github.com/Gitguy268/linkclean/actions/workflows/ci.yml/badge.svg)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/panel-dark.png">
  <img src="assets/panel-light.png" width="320" alt="The LinkClean menu: 1,284 trackers removed, the latest link, youtube.com/watch, with si removed, Undo and Copy, and three earlier links">
</picture>

</div>

LinkClean is a menu bar app for the Mac. Every link you copy loses its tracking parameters before you paste it:

```text
https://shop.example.com/c/laptops?sort=price_asc&gclid=Cj0KCQiA4ZqrBhD7ARIsAH4&utm_source=newsletter
→ https://shop.example.com/c/laptops?sort=price_asc
```

What goes is decided by a small AI model, the `url_cleaner` from my [Browser Guard](https://github.com/Gitguy268/browser-guard) project, running on your Mac through ONNX Runtime. It doesn't need a list of known trackers, and no link leaves the Mac.

## Install

With Homebrew:

```sh
brew install --cask gitguy268/tap/linkclean
```

Or download `LinkClean-0.1.0-macos-arm64.zip` (133 MB, most of it the model and ONNX Runtime) from [Releases](https://github.com/Gitguy268/linkclean/releases), unzip it and move LinkClean to Applications. The app is signed ad hoc, not notarised, so macOS blocks it the first time. Open System Settings, go to Privacy & Security and click Open Anyway. The Homebrew cask takes care of that for you.

LinkClean shows a link in the menu bar. Click it to see what was removed, undo a clean, pause it or have it open at login.

<details>
<summary>Build it yourself</summary>

You need an Apple silicon Mac with macOS 14 or later and the Command Line Tools (`xcode-select --install`). Xcode isn't needed.

```sh
git clone https://github.com/Gitguy268/linkclean && cd linkclean
scripts/fetch.sh      # ONNX Runtime 1.32.0 and the model, about 180 MB, sha256-checked
swift test
scripts/bundle.sh     # dist/LinkClean.app and the zip
open dist/LinkClean.app
```

</details>

## How it works

1. The app checks every 0.3 seconds whether the clipboard has changed. That reads nothing.
2. When it changed, it asks macOS whether the clipboard holds a web link (`detectedPatterns`, macOS 15.4 and later). It skips anything marked as coming from a password manager (`org.nspasteboard.ConcealedType` and the related types).
3. It reads the text and goes on only when the whole text is one `http` or `https` link with a query string.
4. The model scores every parameter from 0 to 1. Its input is the parameter and the first 200 characters of the link, so `t=42s` on YouTube is judged differently from `t=…` elsewhere. A score of 0.5 or more removes the parameter (the threshold in the model's `guard.json`).
5. A short keep-list stops the model from removing keys that hold sign-in or download secrets: anything containing `token`, `nonce`, `sig`, `secret`, `auth`, `session`, `passw`, `credential` or `key`; `code`, `state`, `expires`, `hmac`, `otp` and `ticket`; and every `X-Amz-` and `X-Goog-` key.
6. The rest of the link is kept byte for byte: same order, same encoding, same `#fragment`. The cleaned link goes back on the clipboard, and Undo puts the original back.

<details>
<summary>Inside</summary>

| Part | What it is |
|---|---|
| `Sources/LinkCleanCore/Tokenizer.swift` | Byte-level BPE read from the model's `tokenizer.json` |
| `Sources/LinkCleanCore/URLModel.swift` | The ONNX Runtime C API from Swift, and the model input exactly as Browser Guard trained it |
| `Sources/LinkCleanCore/Cleaner.swift` | Query splitting, the keep-list and the rebuilt link |
| `Sources/LinkClean/` | The SwiftUI menu bar app |
| `Tests/fixtures/parity.json` | Token ids and scores from Python for 505 parameters of real links |

LinkClean ships the FP32 model (128 MB), not the 4× smaller INT8 file. INT8 matched Python on my M4, but on GitHub's Apple silicon runners it scored 91 of the 505 test parameters differently, some by 0.99: ONNX Runtime picks its INT8 kernels by CPU. FP32 gives the same scores on both, and on Apple silicon it is no slower.

Each parameter gets its own model run, so its score never depends on the other parameters in the link.

</details>

## Privacy

- The app makes no network requests. The model is inside the app.
- It reads the clipboard only after macOS reports a web link on it.
- Recent links are kept in memory and are gone when you quit. Only the number of removed trackers and your settings are saved.

## Results

The model's own scores, from [Browser Guard](https://github.com/Gitguy268/browser-guard#results). The real-world test set is 57 links that I wrote by hand and that the model never saw in training. LinkClean ships the FP32 file these scores come from.

| On the real test set | Score |
|---|---|
| Trackers removed (recall) | 71.4% |
| Removed parameters that really were trackers (precision) | 91.8% |
| Needed parameters removed | 4 of 140 (4 links broken) |
| A privacy browser's blocklist, trackers removed | 20.6% |

The four wrong removals were `adultsv2=2` (Skyscanner), `_wpnonce` (WordPress), `t=m` (Apple Maps) and `csf=1` (SharePoint). I added the keep-list after seeing these and the dev set's `token=` on a GitHub raw link. The keep-list now stops `_wpnonce` and `token`, but because I chose it after seeing those mistakes, I don't claim a new score for it.

What I tested in LinkClean itself on 2026-12-20, on a MacBook Air M4 with macOS 27.2:

| Tested | Result |
|---|---|
| Token ids against the Python tokenizer, 505 parameters | all equal |
| Scores against Python ONNX Runtime, on the M4 and on GitHub's macOS runner | all within 0.001 |
| Browser Guard's own keep and clean cases | same results |
| A copied tracker link | cleaned |
| 30 copied links, time to cleaned clipboard | median 175 ms, 95th percentile 192 ms (includes the 0.3 s check) |
| A copy marked as from a password manager | left alone |
| A link inside a sentence | left alone |

| Not tested | |
|---|---|
| macOS 14 and 15 | built for them, not run |
| The "paste from other apps" prompt | macOS 27.2 read the clipboard without asking here; other setups may ask once |
| Open at login on an ad hoc signed app | not checked |

## Limits

- Apple silicon only: ONNX Runtime publishes no Intel Mac build of 1.32.
- Not notarised (that needs a paid Apple Developer ID).
- The model learned from English and Dutch links. Other languages are untested.
- Short opaque trackers that look like normal keys are kept, such as Bing's `sp` and `qs` or Booking's `aid`.
- It breaks a link now and then. Undo is in the menu.
- Only a clipboard that holds exactly one link is cleaned, not links inside longer text.

## Licence

MIT, see [LICENSE](LICENSE). The model is Apache-2.0 and ONNX Runtime is MIT; both are downloaded by `scripts/fetch.sh` and listed in [NOTICE](NOTICE). Site names in the examples are only examples; LinkClean is not affiliated with any of them.
