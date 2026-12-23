#!/bin/zsh
# Builds and self-tests "dist/File Shelf.app". Does not install it anywhere.
set -e
cd "${0:A:h}"
APP="dist/File Shelf.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/Info.plist"
cp AppIcon.icns "$APP/Contents/Resources/"
# Apple Silicon and Intel, built side by side and joined
pids=()
for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target "$arch-apple-macos13.0" main.swift -o "dist/$arch" & pids+=($!)
done
for pid in $pids; do wait $pid; done
lipo -create dist/arm64 dist/x86_64 -output "$APP/Contents/MacOS/FileShelf"
rm dist/arm64 dist/x86_64
# Without a stable requirement macOS ties "Open at Login" to this exact build, and the next build loses it.
ID=$(plutil -extract CFBundleIdentifier raw Info.plist)
codesign --force --sign - -r="designated => identifier \"$ID\"" "$APP"
codesign --verify --strict "$APP"
"$APP/Contents/MacOS/FileShelf" --selftest
echo "Built: ${PWD}/$APP"
