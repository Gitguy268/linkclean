#!/bin/sh
# Renders the panel with sample links (real model) to assets/panel-light.png and assets/panel-dark.png.
# Debug build: the --snapshot mode is compiled only there.
set -eu
root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
tmp=$(mktemp -d)
CONFIG=debug OUT="$tmp" "$root/scripts/bundle.sh" >/dev/null
bin="$tmp/LinkClean.app/Contents/MacOS/LinkClean"
"$bin" --snapshot "$root/assets/panel-light.png" -AppleLanguages '(en)' -AppleLocale en_US
"$bin" --snapshot "$root/assets/panel-dark.png" --dark -AppleLanguages '(en)' -AppleLocale en_US
rm -rf "$tmp"
