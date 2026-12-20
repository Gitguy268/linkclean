# Contributing

Thanks for helping with LinkClean.

By taking part you agree to the [Code of Conduct](CODE_OF_CONDUCT.md). Report security problems privately: see [SECURITY.md](SECURITY.md).

## A link that came out wrong

Open an [issue](https://github.com/Gitguy268/linkclean/issues/new/choose) with the link, what LinkClean did and what it should have done. Remove tokens, email addresses and anything private from the link first.

The model itself lives in [browser-guard](https://github.com/Gitguy268/browser-guard). A wrong verdict on a parameter is fixed there by retraining. A key that must never be stripped can go on the keep-list in `Sources/LinkCleanCore/Cleaner.swift`.

## Making a change

You need an Apple silicon Mac with macOS 14 or later and the Xcode Command Line Tools (`xcode-select --install`).

1. Fork the repository and create a branch from `main`.
2. Download ONNX Runtime and the model (about 180 MB, every file is checked against a pinned sha256):

   ```sh
   scripts/fetch.sh
   ```

3. Run the tests and build the app:

   ```sh
   swift test
   scripts/bundle.sh        # dist/LinkClean.app and the zip
   open dist/LinkClean.app
   ```

4. If you change the panel, render new screenshots with `scripts/screenshots.sh`.
5. Open a pull request with the template filled in.

`Tests/fixtures/parity.json` holds token ids and model scores from Python. If you change the tokenizer or the model input, the tests compare against it; regenerate it only when the model itself changes (`scripts/make_fixture.py`, it needs a browser-guard checkout).
