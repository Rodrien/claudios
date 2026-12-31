#!/usr/bin/env bash
# Writes the signed update feed, appcast.xml, for a packaged Claudios.zip. Every
# installed Claudios reads it to find the newest release (docs/auto-updates.md).
#
# usage: SPARKLE_PRIVATE_KEY=... scripts/make-appcast.sh <dist-dir> <notes.md> <download-url-prefix> [release-url]
set -euo pipefail

dist="$1" notes="$2" prefix="$3" page="${4:-}"
here="$(cd "$(dirname "$0")" && pwd)"
tools="$here/../.build/artifacts/sparkle/Sparkle/bin"

if [[ -z "${SPARKLE_PRIVATE_KEY:-}" ]]; then
  echo "SPARKLE_PRIVATE_KEY is empty. See 'The signing key' in docs/auto-updates.md." >&2
  exit 1
fi
[[ -x "$tools/generate_appcast" ]] || { echo "No Sparkle tools: run 'swift package resolve' first." >&2; exit 1; }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir "$work/archives" "$work/app"
cp "$dist/Claudios.zip" "$work/archives/"
cp "$notes" "$work/archives/Claudios.md"   # same name as the zip: its release notes

args=(--ed-key-file - --embed-release-notes --maximum-deltas 0 --download-url-prefix "$prefix")
[[ -n "$page" ]] && args+=(--link "$page" --full-release-notes-url "$page")
"$tools/generate_appcast" "${args[@]}" "$work/archives" <<<"$SPARKLE_PRIVATE_KEY"

# A release signed with any other key than the one inside the app would be
# refused by every installed Claudios, so check before anyone sees it.
ditto -x -k "$dist/Claudios.zip" "$work/app"
public_key="$(/usr/libexec/PlistBuddy -c 'Print :SUPublicEDKey' "$work/app/Claudios.app/Contents/Info.plist")"
signature="$(sed -n 's/.*<enclosure.*sparkle:edSignature="\([^"]*\)".*/\1/p' "$work/archives/appcast.xml")"
if [[ -z "$signature" ]]; then
  echo "The update wasn't signed: SPARKLE_PRIVATE_KEY doesn't match SUPublicEDKey in Info.plist." >&2
  exit 1
fi
swift "$here/verify-update.swift" "$dist/Claudios.zip" "$public_key" "$signature"

cp "$work/archives/appcast.xml" "$dist/appcast.xml"
echo "Wrote $dist/appcast.xml"
