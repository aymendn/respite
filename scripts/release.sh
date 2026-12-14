#!/usr/bin/env bash
# Make a versioned, ready-to-upload Respite release in dist/<version>/ (git-ignored).
#
#   scripts/release.sh 0.2.0
#   scripts/release.sh 0.2.0-beta.1          # suffix goes in file names; the app shows 0.2.0
#   scripts/release.sh 0.2.0 --skip-tests
#
# Produces:
#   dist/0.2.0/Respite-0.2.0.dmg     drag-to-Applications disk image
#   dist/0.2.0/Respite-0.2.0.zip     zipped .app (also what auto-updaters usually want)
#   dist/0.2.0/SHA256SUMS.txt
#   dist/0.2.0/RELEASE_NOTES.md      template to fill in, used as the GitHub release body
#
# Signing: ad-hoc by default (no Apple account needed; people allow it once in System Settings →
# Privacy & Security). If a "Developer ID Application" certificate is in your keychain it's used instead,
# or pick one with SIGN_IDENTITY="Developer ID Application: …". Set NOTARY_PROFILE to a profile
# stored with `xcrun notarytool store-credentials` to notarize and staple too.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

usage() { echo "usage: scripts/release.sh <version, e.g. 0.2.0 or 0.2.0-beta.1> [--skip-tests]" >&2; exit 2; }
VERSION="${1:-}"; [[ -n "$VERSION" ]] || usage
VERSION="${VERSION#v}"
[[ "$VERSION" =~ ^([0-9]+\.[0-9]+(\.[0-9]+)?)(-[0-9A-Za-z.]+)?$ ]] || { echo "bad version: $VERSION" >&2; usage; }
APP_VERSION="${BASH_REMATCH[1]}"          # what macOS shows (CFBundleShortVersionString)
SKIP_TESTS=0; [[ "${2:-}" == "--skip-tests" ]] && SKIP_TESTS=1

# Build number: commit count when there's history, otherwise a timestamp. Always increases.
if BUILD_NUMBER="$(git rev-list --count HEAD 2>/dev/null)"; then :; else BUILD_NUMBER="$(date +%Y%m%d%H%M)"; fi

OUT="$ROOT/dist/$VERSION"
WORK="$ROOT/build/release-$VERSION"
DERIVED="$WORK/DerivedData"
NAME="Respite-$VERSION"

if [[ -d "$OUT" ]]; then
  read -r -p "dist/$VERSION already exists. Replace it? [y/N] " ok
  [[ "$ok" == [yY] ]] || exit 1
  rm -rf "$OUT"
fi
rm -rf "$WORK"; mkdir -p "$OUT" "$WORK"

step() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
quiet() { if command -v xcbeautify >/dev/null; then "$@" | xcbeautify; else "$@" -quiet; fi; }

if [[ $SKIP_TESTS == 0 ]]; then
  step "Running tests"
  quiet xcodebuild -project Respite.xcodeproj -scheme Respite -configuration Debug -derivedDataPath "$DERIVED" test
fi

step "Building Respite $APP_VERSION ($BUILD_NUMBER), Release"
quiet xcodebuild -project Respite.xcodeproj -scheme Respite -configuration Release -derivedDataPath "$DERIVED" \
  MARKETING_VERSION="$APP_VERSION" CURRENT_PROJECT_VERSION="$BUILD_NUMBER" build
APP="$WORK/Respite.app"
ditto "$DERIVED/Build/Products/Release/Respite.app" "$APP"

step "Signing"
IDENTITY="${SIGN_IDENTITY:-}"
if [[ -z "$IDENTITY" ]]; then
  IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p' | head -1)"
fi
if [[ -n "$IDENTITY" ]]; then
  echo "Using: $IDENTITY"
  codesign --force --deep --options runtime --timestamp --sign "$IDENTITY" "$APP"
else
  echo "No Developer ID certificate: ad-hoc signing (users allow it once in Privacy & Security)."
  codesign --force --deep --sign - "$APP"
fi
codesign --verify --deep --strict "$APP"

notarize() {
  [[ -n "${NOTARY_PROFILE:-}" && -n "$IDENTITY" ]] || return 0
  step "Notarizing $(basename "$1")"
  xcrun notarytool submit "$1" --keychain-profile "$NOTARY_PROFILE" --wait
}

step "Zipping"
ZIP="$OUT/$NAME.zip"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
if [[ -n "${NOTARY_PROFILE:-}" && -n "$IDENTITY" ]]; then
  notarize "$ZIP"
  xcrun stapler staple "$APP"
  rm "$ZIP"; ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"   # re-zip with the stapled ticket
fi

step "Making disk image"
STAGE="$WORK/dmg"; mkdir -p "$STAGE"
ditto "$APP" "$STAGE/Respite.app"
ln -s /Applications "$STAGE/Applications"
DMG="$OUT/$NAME.dmg"
hdiutil create -quiet -volname "Respite $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG"
[[ -n "$IDENTITY" ]] && codesign --force --sign "$IDENTITY" --timestamp "$DMG"
if [[ -n "${NOTARY_PROFILE:-}" && -n "$IDENTITY" ]]; then notarize "$DMG"; xcrun stapler staple "$DMG"; fi

step "Checksums and notes"
(cd "$OUT" && shasum -a 256 "$NAME.dmg" "$NAME.zip" > SHA256SUMS.txt)
PREV_TAG="$(git describe --tags --abbrev=0 2>/dev/null || true)"
{
  echo "## Respite $VERSION"
  echo
  echo "### What's new"
  echo
  if [[ -n "$PREV_TAG" ]]; then git log --pretty='- %s' "$PREV_TAG"..HEAD; else echo "- First release"; fi
  echo
  echo "### Install"
  echo
  echo "Download \`$NAME.dmg\`, open it and drag Respite to Applications. Requires macOS 14 or later."
  if [[ -z "$IDENTITY" ]]; then
    echo
    echo "Respite isn't notarized yet, so macOS asks once before the first launch: open Respite, choose **Done**, then go to"
    echo "**System Settings → Privacy & Security** and click **Open Anyway**. (On macOS 14 you can right-click the app → **Open** instead.)"
  fi
  echo
  echo "### Checksums (SHA-256)"
  echo
  echo '```'
  cat "$OUT/SHA256SUMS.txt"
  echo '```'
} > "$OUT/RELEASE_NOTES.md"

PRE=""; [[ "$VERSION" == *-* ]] && PRE=" --prerelease"
step "Done: dist/$VERSION"
ls -lh "$OUT"
cat <<EOF

Edit dist/$VERSION/RELEASE_NOTES.md, then publish with:
  git tag v$VERSION && git push origin v$VERSION
  gh release create v$VERSION dist/$VERSION/$NAME.dmg dist/$VERSION/$NAME.zip dist/$VERSION/SHA256SUMS.txt \\
    --title "Respite $VERSION" --notes-file dist/$VERSION/RELEASE_NOTES.md$PRE
EOF
