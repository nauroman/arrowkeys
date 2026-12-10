#!/bin/bash
# Builds ArrowKeys-macOS.pkg into the folder $1. With a second folder, also keeps ArrowKeys.app
# there, for the update that packaging/mac-update.sh makes of it.
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$1"
out=$(cd "$1" && pwd)
# Sparkle updates the Developer ID build (macos/Updater.h). Pinned: a new version is a deliberate
# change, checked like any other. The checksum is the one GitHub lists for the release asset.
sparkle_version=2.10.1
sparkle_sha256=1a856d2a9edb8e628de88121d7be04cf0e2167f8641650b78fca00b14244cf27
sparkle=${SPARKLE_DIR:-$repo/.build/sparkle-$sparkle_version}
if [[ ! -d "$sparkle/Sparkle.framework" ]]; then
  rm -rf "$sparkle" && mkdir -p "$sparkle"
  curl -fsSL --retry 3 -o "$sparkle.tar.xz" \
    "https://github.com/sparkle-project/Sparkle/releases/download/$sparkle_version/Sparkle-$sparkle_version.tar.xz"
  echo "$sparkle_sha256  $sparkle.tar.xz" | shasum -a 256 -c -
  tar -xJf "$sparkle.tar.xz" -C "$sparkle"
  rm "$sparkle.tar.xz"
fi
# Where installed apps read the list of versions: the newest release, which is always the newest
# Mac release (Windows releases are never marked latest). The public half of the update key; the
# private half signs each update and is the SPARKLE_ED_KEY secret of the mac-release environment.
feed_url=https://github.com/nauroman/arrowkeys/releases/latest/download/appcast.xml
update_key=mE1/KMeV2aJhhBjCJ+uJRU99w0sQwSkpVbbHY4hfHTQ=
# macos/Info.plist is the one place that holds the version.
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$repo/macos/Info.plist")
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
app="$stage/payload/ArrowKeys.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Frameworks"
cp "$repo/macos/Info.plist" "$app/Contents/"
cp "$repo/LICENSE" "$app/Contents/Resources/"
# Sparkle's MIT license asks for its text, with the notices of the code it bundles, in every copy.
cp "$sparkle/LICENSE" "$app/Contents/Resources/Sparkle-LICENSE.txt"
cp "$repo/assets/ArrowKeys.icns" "$repo/assets/ArrowKeysMenuTemplate.svg" "$app/Contents/Resources/"
xcrun clang -arch arm64 -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -Os \
  -framework Cocoa -framework Carbon -framework ApplicationServices -framework ServiceManagement -framework IOKit -framework Security \
  -F "$sparkle" -framework Sparkle -Wl,-rpath,@executable_path/../Frameworks \
  "$repo/macos/ArrowKeys.m" -o "$app/Contents/MacOS/ArrowKeys"
# Its XPC services are for sandboxed apps only.
ditto "$sparkle/Sparkle.framework" "$app/Contents/Frameworks/Sparkle.framework"
rm -rf "$app/Contents/Frameworks/Sparkle.framework/Versions/B/XPCServices" "$app/Contents/Frameworks/Sparkle.framework/XPCServices"
# Release builds sign with Developer ID, which keeps Accessibility access across updates, and
# update themselves. Other builds are signed ad hoc and never update. See .github/workflows/build.yml.
# Updates must carry the update key's signature, checked before the zip is even unpacked, and so
# must the list of versions. Without these keys Sparkle would also take an update signed only by
# any certificate of the team, and an unsigned list.
if [[ -n ${MAC_APP_IDENTITY:-} ]]; then
  if [[ -z $update_key ]]; then echo "build-mac.sh has no update_key, the public key of the updates." >&2; exit 1; fi
  plist=(/usr/libexec/PlistBuddy "$app/Contents/Info.plist")
  "${plist[@]}" -c "Add :SUFeedURL string $feed_url" -c "Add :SUPublicEDKey string $update_key" \
    -c "Add :SUEnableAutomaticChecks bool true" -c "Add :SUAutomaticallyUpdate bool true" \
    -c "Add :SUScheduledCheckInterval integer 86400" \
    -c "Add :SUVerifyUpdateBeforeExtraction bool true" -c "Add :SURequireSignedFeed bool true"
  sign=(codesign --force --options runtime --timestamp --sign "$MAC_APP_IDENTITY")
else
  sign=(codesign --force --sign -)
fi
# From the inside out: each signature seals what is inside it as it is.
framework="$app/Contents/Frameworks/Sparkle.framework"
"${sign[@]}" "$framework/Versions/B/Autoupdate" "$framework/Versions/B/Updater.app"
"${sign[@]}" "$framework"
"${sign[@]}" --identifier com.nauroman.ArrowKeys "$app"
codesign --verify --strict --deep "$app"
if [[ -n ${2:-} ]]; then
  mkdir -p "$2"
  rm -rf "$2/ArrowKeys.app"
  ditto "$app" "$2/ArrowKeys.app"
fi
installer_signing=()
if [[ -n ${MAC_INSTALLER_IDENTITY:-} ]]; then installer_signing=(--sign "$MAC_INSTALLER_IDENTITY" --timestamp); fi
mkdir "$stage/scripts"
install -m 755 "$repo/packaging/macos-postinstall" "$stage/scripts/postinstall"
# Always install into /Applications. pkgbuild marks app bundles relocatable by default, and then
# Installer updates any other copy with the same bundle ID that Spotlight finds (an old build in
# Downloads, say) and leaves Applications without ArrowKeys.
pkgbuild --analyze --root "$stage/payload" "$stage/component.plist"
plutil -replace 0.BundleIsRelocatable -bool NO "$stage/component.plist"
pkgbuild --root "$stage/payload" --component-plist "$stage/component.plist" --scripts "$stage/scripts" \
  --install-location /Applications \
  --identifier com.nauroman.arrowkeys.native --version "$version" "$stage/ArrowKeysApp.pkg"
cp -R "$repo/packaging/mac-resources" "$stage/resources"
sips -j "$repo/packaging/installer-background.js" "$repo/assets/ArrowKeys.png" --out "$stage/resources/ArrowKeys.png" >/dev/null
sed "s/@VERSION@/$version/" "$repo/packaging/macos-distribution.xml" > "$stage/distribution.xml"
productbuild --distribution "$stage/distribution.xml" --resources "$stage/resources" \
  --package-path "$stage" ${installer_signing[@]+"${installer_signing[@]}"} "$out/ArrowKeys-macOS.pkg"
