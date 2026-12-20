#!/bin/sh
# Collects the landing page (site/ plus the images it shares with the README) into one folder.
#   scripts/site.sh _site
set -eu
root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
out=${1:?usage: scripts/site.sh OUT_DIR}
rm -rf "$out"
mkdir -p "$out"
cp -R "$root"/site/. "$out/"
cp "$root/assets/panel-light.png" "$root/assets/panel-dark.png" "$root/assets/icon.svg" "$out/"
