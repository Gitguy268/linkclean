#!/bin/sh
# Builds LinkClean.app (signed ad hoc) and a zip of it. Run scripts/fetch.sh first.
#   scripts/bundle.sh            release build into dist/
#   CONFIG=debug OUT=/tmp/x scripts/bundle.sh
set -eu
root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
config=${CONFIG:-release}
out=${OUT:-"$root/dist"}
version=$(cat "$root/VERSION")
cd "$root"

swift build -c "$config" --product LinkClean
bin="$(swift build -c "$config" --show-bin-path)/LinkClean"

app="$out/LinkClean.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks" "$app/Contents/Resources/url_cleaner"
cp "$bin" "$app/Contents/MacOS/LinkClean"
cp Vendor/onnxruntime/lib/libonnxruntime.1.dylib "$app/Contents/Frameworks/"
cp Vendor/url_cleaner/url_cleaner_int8.onnx Vendor/url_cleaner/tokenizer.json Vendor/url_cleaner/guard.json "$app/Contents/Resources/url_cleaner/"
cp assets/AppIcon.icns LICENSE NOTICE "$app/Contents/Resources/"
cp Vendor/onnxruntime/lib/LICENSE "$app/Contents/Resources/LICENSE-onnxruntime"
cp licenses/Apache-2.0.txt "$app/Contents/Resources/LICENSE-url-cleaner"

# the dev rpath points into Vendor/; the app finds the dylib in its own Frameworks folder
install_name_tool -delete_rpath "$root/Vendor/onnxruntime/lib" "$app/Contents/MacOS/LinkClean"
install_name_tool -add_rpath "@executable_path/../Frameworks" "$app/Contents/MacOS/LinkClean"

cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>LinkClean</string>
  <key>CFBundleDisplayName</key><string>LinkClean</string>
  <key>CFBundleIdentifier</key><string>io.github.gitguy268.linkclean</string>
  <key>CFBundleExecutable</key><string>LinkClean</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$version</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHumanReadableCopyright</key><string>Copyright (c) 2026 Lucas Van De Weerd. MIT licence.</string>
</dict>
</plist>
PLIST

codesign --force --sign - "$app/Contents/Frameworks/libonnxruntime.1.dylib"
codesign --force --sign - "$app"
codesign --verify --strict "$app"

zip="$out/LinkClean-$version-macos-arm64.zip"
rm -f "$zip"
ditto -c -k --keepParent "$app" "$zip"
echo "$app"
echo "$zip"
