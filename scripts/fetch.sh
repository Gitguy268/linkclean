#!/bin/sh
# Downloads ONNX Runtime and the browser-guard URL model into Vendor/, checking every sha256.
#   scripts/fetch.sh
set -eu
root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
ort_version=1.32.0
ort_sha=8ddca23f532b9d4fbb279ba9b08dab6c0ac94fdc9aec2eb44a1db7049216c043
hf_rev=2398e85edd51991c81f16dde1428196d6915f9e9 # Lucasgitguy-co/browser-guard
vendor="$root/Vendor"
tmp=$(mktemp -d) # internal disk: the tarball has symlinks, which exFAT can't hold
trap 'rm -rf "$tmp"' EXIT

get() { # url file sha256
  curl -fsSL --retry 3 -o "$2" "$1"
  echo "$3  $2" | shasum -a 256 -c - >/dev/null || { echo "sha256 mismatch: $1" >&2; exit 1; }
}

if [ ! -f "$vendor/onnxruntime/lib/libonnxruntime.1.dylib" ]; then
  get "https://github.com/microsoft/onnxruntime/releases/download/v$ort_version/onnxruntime-osx-arm64-$ort_version.tgz" "$tmp/ort.tgz" "$ort_sha"
  tar -xzf "$tmp/ort.tgz" -C "$tmp"
  src="$tmp/onnxruntime-osx-arm64-$ort_version"
  mkdir -p "$vendor/onnxruntime/include" "$vendor/onnxruntime/lib"
  cp "$src"/include/*.h "$vendor/onnxruntime/include/"
  # the install name is @rpath/libonnxruntime.1.dylib; copy under that name, no symlinks
  cp "$src/lib/libonnxruntime.$ort_version.dylib" "$vendor/onnxruntime/lib/libonnxruntime.1.dylib"
  cp "$src/LICENSE" "$vendor/onnxruntime/lib/"
fi

model="$vendor/url_cleaner"
mkdir -p "$model"
while read -r file sha; do
  [ -f "$model/$file" ] && echo "$sha  $model/$file" | shasum -a 256 -c - >/dev/null 2>&1 && continue
  get "https://huggingface.co/Lucasgitguy-co/browser-guard/resolve/$hf_rev/url_cleaner/$file" "$model/$file" "$sha"
done <<EOF
url_cleaner_int8.onnx 9fea48bc386d144005bd23eea9fcef4caf0d853f0ed26275c280e7913bdd8e8a
tokenizer.json 6c8aaa9a542084f2457eab775d4eeb51f92a70c0fd9de28d5edb0ddec3c08d30
guard.json 7410efbf4f85eb76162b0eefb29a793ccda3a456429e0de76436e7caeebcf933
EOF
echo "Vendor ready: ONNX Runtime $ort_version, url_cleaner @ ${hf_rev%"${hf_rev#???????}"}"
