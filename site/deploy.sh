#!/bin/sh
# Publishes site/public to https://local-agent-ime.pages.dev. Run it after every release too:
# the download links, version and size are filled in here from the latest GitHub release.
# Needs gh, and npx wrangler signed in to Cloudflare. Pass --build-only to write build/site and stop.
set -e
cd "$(dirname "$0")/.."
out=build/site
release=$(gh release view -R LintaoAmons/local-agent-ime --json tagName,assets \
    -q '[.assets[] | select(.name | endswith("-arm64.zip"))][0] as $zip | "\(.tagName) \($zip.url) \($zip.size / 1000000 | round)"')
set -- "$1" $release
case "$3" in https://github.com/*.zip) ;; *) echo "No zip in the latest release: $release" >&2; exit 1 ;; esac
rm -rf "$out"
mkdir -p build
cp -R site/public "$out"
sed -i '' -e "s|__VERSION__|${2#v}|g" -e "s|__ZIP__|$3|g" -e "s|__SIZE__|$4|g" "$out/index.html" "$out/zh/index.html"
echo "Built $out for $2"
[ "$1" = --build-only ] || npx --yes wrangler pages deploy "$out" --project-name local-agent-ime --branch main --commit-dirty=true
