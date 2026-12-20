#!/bin/sh
# Builds a minimal app bundle, so macOS grants permissions to the app and not to your terminal.
# Needs a Mac with Apple silicon, macOS 26 or later, and swiftc from Xcode or the Command Line Tools.
# Signs ad hoc by default. Set SIGN_IDENTITY to a Developer ID Application identity for a release (see release.sh).
set -e
cd "$(dirname "$0")"
[ -f vendor/complete ] || ./fetch.sh
app="build/Local Agent IME.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
plutil -lint -s Languages/*.lproj/*.strings
cp -R Languages/*.lproj "$app/Contents/Resources/"
cp -R vendor/model "$app/Contents/Resources/Model"
cp -R ThirdParty "$app/Contents/Resources/Licenses"
cp vendor/licenses/* "$app/Contents/Resources/Licenses/"
libs=$(ls vendor/lib/lib*.a | grep -v portaudio)   # portaudio is sherpa-onnx's own microphone code, not used here
swiftc -O -swift-version 5 -target arm64-apple-macos26.0 -I vendor/include ./*.swift $libs -lc++ -framework Foundation \
    -Xlinker -dead_strip -o "$app/Contents/MacOS/local-agent-ime"
if [ -n "$SIGN_IDENTITY" ]; then
    codesign --force --options runtime --timestamp --entitlements Entitlements.plist --sign "$SIGN_IDENTITY" "$app"
else
    codesign --force --sign - "$app"
fi
echo "Built: $(pwd)/$app"
