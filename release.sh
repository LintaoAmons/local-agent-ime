#!/bin/sh
# Builds, signs with Developer ID, notarizes, staples and zips a release. For the maintainer only.
# Credentials come from the environment and never go into this repository:
#   SIGN_IDENTITY   e.g. "Developer ID Application"
#   ASC_KEY_PATH, ASC_KEY_ID, ASC_ISSUER_ID   an App Store Connect API key
set -e
cd "$(dirname "$0")"
: "${SIGN_IDENTITY:?}" "${ASC_KEY_PATH:?}" "${ASC_KEY_ID:?}" "${ASC_ISSUER_ID:?}"
./build.sh
app="build/Local Agent IME.app"
zip="build/local-agent-ime-$(plutil -extract CFBundleShortVersionString raw Info.plist)-$(uname -m).zip"
rm -f "$zip"
ditto -c -k --keepParent "$app" "$zip"
xcrun notarytool submit "$zip" --key "$ASC_KEY_PATH" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID" --wait
xcrun stapler staple "$app"   # fails if Apple did not accept the app
rm "$zip"                     # zip again, now with the ticket inside
ditto -c -k --keepParent "$app" "$zip"
xcrun stapler validate "$app"
spctl -a -vv "$app"
shasum -a 256 "$zip"
