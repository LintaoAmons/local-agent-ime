#!/bin/sh
# Builds a minimal app bundle, so macOS grants permissions to the app and not to your terminal.
# Needs macOS 26 or later and swiftc from Xcode or the Command Line Tools.
# Signs ad hoc by default. Set SIGN_IDENTITY to a Developer ID Application identity for a release (see release.sh).
set -e
cd "$(dirname "$0")"
app="build/Local Agent IME.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
plutil -lint -s Languages/*.lproj/*.strings
cp -R Languages/*.lproj "$app/Contents/Resources/"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos26.0" main.swift -o "$app/Contents/MacOS/local-agent-ime"
if [ -n "$SIGN_IDENTITY" ]; then
    codesign --force --options runtime --timestamp --entitlements Entitlements.plist --sign "$SIGN_IDENTITY" "$app"
else
    codesign --force --sign - "$app"
fi
echo "Built: $(pwd)/$app"
