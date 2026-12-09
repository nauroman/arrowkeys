#!/bin/bash
# Makes the update that installed copies of ArrowKeys download (Sparkle, see macos/Updater.h) from
# the Developer ID app that packaging/build-mac.sh kept:
#   $2/ArrowKeys-macOS-update.zip  the notarized, stapled app, signed with the update key
#   $2/appcast.xml                 the list of versions naming it, signed with the update key too
# Both go into the GitHub release. Installed apps read the list from releases/latest, so a new
# Mac release reaches them within a day.
#
#   packaging/mac-update.sh <ArrowKeys.app> <output folder>
#
# REQUIRE_NEWER=0 (a dry run) only warns when the build number is not above the published one.
# Needs SPARKLE_ED_KEY, the private half of the update key, and ASC_KEY_PATH, ASC_KEY_ID and
# ASC_ISSUER_ID for notarization (see notarize-mac.sh). The update key was made once with Sparkle's
#   generate_keys --account arrowkeys
# and the private half exported with  generate_keys --account arrowkeys -x <file>  into the secret.
# Without it no update can be signed: keep the copy in the keychain.
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
app=$1
mkdir -p "$2"
out=$(cd "$2" && pwd)
: "${SPARKLE_ED_KEY:?SPARKLE_ED_KEY, the private update key, is not set}"
sparkle=${SPARKLE_DIR:-$repo/.build/sparkle-2.10.1}
sign_update=$sparkle/bin/sign_update
info() { /usr/libexec/PlistBuddy -c "Print :$1" "$app/Contents/Info.plist"; }
version=$(info CFBundleShortVersionString)
build=$(info CFBundleVersion)
min_os=$(info LSMinimumSystemVersion)
feed_url=$(info SUFeedURL)
releases=https://github.com/nauroman/arrowkeys/releases
zip=$out/ArrowKeys-macOS-update.zip
appcast=$out/appcast.xml
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Sparkle offers an update only for a higher build number (CFBundleVersion): a lower one would
# never reach anybody, and nothing would say so. The first release with updates has no list yet.
status=$(curl -sSL --retry 3 -o "$work/live.xml" -w '%{http_code}' "$feed_url")
if [[ $status == 200 ]]; then
  live=$(sed -nE 's|.*<sparkle:version>([0-9]+)</sparkle:version>.*|\1|p' "$work/live.xml" | sort -n | tail -1)
  [[ -n $live ]] || { echo "No version found in $feed_url." >&2; exit 1; }
  if (( build <= live )); then
    echo "CFBundleVersion $build is not above the published $live: raise it in macos/Info.plist." >&2
    [[ ${REQUIRE_NEWER:-1} == 0 ]] || exit 1
  fi
elif [[ $status != 404 ]]; then
  echo "Could not read the published list of versions, $feed_url (HTTP $status)." >&2
  exit 1
fi

# The app was notarized inside the package, but its ticket is stapled only to the package. Submit
# the app on its own, so its own ticket can be stapled and the update opens offline too.
ditto -c -k --keepParent "$app" "$work/notarize.zip"
bash "$repo/packaging/notarize-mac.sh" "$work/notarize.zip" "$app"
rm -f "$zip"
ditto -c -k --norsrc --noextattr --keepParent "$app" "$zip"
mkdir "$work/check"
ditto -x -k "$zip" "$work/check"
codesign --verify --strict --deep "$work/check/ArrowKeys.app"
xcrun stapler validate "$work/check/ArrowKeys.app"
spctl --assess --type execute --verbose=2 "$work/check/ArrowKeys.app"

signature=$(printenv SPARKLE_ED_KEY | "$sign_update" --ed-key-file - "$zip") # sparkle:edSignature="…" length="…"
[[ $signature == *'sparkle:edSignature="'* ]] || { echo "Could not sign the update: $signature" >&2; exit 1; }
cat > "$appcast" <<XML
<?xml version="1.0" encoding="utf-8"?>
<!-- The newest version of ArrowKeys for Mac, read once a day by the installed apps. Written and
     signed with the update key by packaging/mac-update.sh (the signature is the comment at the
     end): any change needs a new signature, and the apps refuse a list without a valid one. -->
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>ArrowKeys</title>
    <link>https://nauroman.github.io/arrowkeys/</link>
    <item>
      <title>ArrowKeys $version</title>
      <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <sparkle:version>$build</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$min_os</sparkle:minimumSystemVersion>
      <sparkle:fullReleaseNotesLink>$releases/tag/v$version</sparkle:fullReleaseNotesLink>
      <enclosure url="$releases/download/v$version/$(basename "$zip")" type="application/octet-stream" $signature/>
    </item>
  </channel>
</rss>
XML
xmllint --noout "$appcast"
# The public key the app holds (build-mac.sh's update_key) must be the private key's: otherwise
# every installed app would refuse this update and all later ones.
public_key=$(info SUPublicEDKey)
cat > "$work/public-key.swift" <<'SWIFT'
import CryptoKit
import Foundation
// Sparkle's exported key is the 32-byte seed; keys of older Sparkle versions are 96 bytes that end
// with the public key.
let text = String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self)
guard let key = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)) else { exit(1) }
switch key.count {
case 32: print(try! Curve25519.Signing.PrivateKey(rawRepresentation: key).publicKey.rawRepresentation.base64EncodedString())
case 96: print(key.suffix(32).base64EncodedString())
default: exit(1)
}
SWIFT
derived=$(printenv SPARKLE_ED_KEY | xcrun swift "$work/public-key.swift") || { echo "SPARKLE_ED_KEY is not a Sparkle key." >&2; exit 1; }
if [[ $derived != "$public_key" ]]; then
  echo "SPARKLE_ED_KEY belongs to the public key $derived, but the app holds $public_key." >&2
  exit 1
fi
ed_signature=$(sed -nE 's/.*edSignature="([^"]+)".*/\1/p' <<<"$signature")
printenv SPARKLE_ED_KEY | "$sign_update" --ed-key-file - --verify "$zip" "$ed_signature"
printenv SPARKLE_ED_KEY | "$sign_update" --ed-key-file - --disable-signing-warning "$appcast" >/dev/null
printenv SPARKLE_ED_KEY | "$sign_update" --ed-key-file - --verify "$appcast"
grep -q '^<!-- sparkle-signatures:$' "$appcast" || { echo "$appcast is not signed." >&2; exit 1; }
xmllint --noout "$appcast"
echo "Update $version ($build) for public key $public_key: $zip and $appcast"
