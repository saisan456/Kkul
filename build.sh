#!/bin/zsh
# Builds Kkul and installs it to ~/Applications/Kkul.app, or makes a notarized
# release to share. Build products live in ~/Library/Developer/Kkul, outside
# the repo (and outside Dropbox or iCloud, which would try to sync them).
#
# Usage: ./build.sh            release build, install
#        ./build.sh --debug    debug build, install
#        ./build.sh --open     install, then quit the running copy and open the new one
#        ./build.sh --release  universal (Apple Silicon + Intel) build in a DMG to share:
#                              ~/Library/Developer/Kkul/dist/Kkul-<version>.dmg
#        ./build.sh --release --ad-hoc   the same, signed ad hoc even if you have a Developer ID
#        ./build.sh --official the official-only build (no private course), in its own build folder
#
# Two builds: with the owner's private course in Private/ (git-ignored) an everyday build
# includes it; without it, or with --official or KKUL_OFFICIAL_ONLY=1, Kkul is official-only. A release is always official-only, and refuses to package a binary that names
# the private course.
# KKUL_APP installs somewhere other than ~/Applications/Kkul.app (to test without replacing it);
# KKUL_SCRATCH picks the build folder.
#
# Without a Developer ID certificate (free), --release signs ad hoc: the DMG is ready for
# GitHub Releases, but Apple hasn't checked it, so people allow it once in System Settings >
# Privacy & Security > Open Anyway. The DMG carries a note that says how.
#
# For a notarized release that opens without that step, --release needs, once:
#   1. A "Developer ID Application" certificate (Apple Developer Program, then
#      Xcode > Settings > Accounts > Manage Certificates > + > Developer ID Application).
#   2. Notary credentials in your keychain, saved under the profile name kkul-notary:
#        xcrun notarytool store-credentials kkul-notary --apple-id <your Apple ID> --team-id <team id>
#      It asks for an app-specific password (account.apple.com > Sign-In and Security).
#   SIGN_IDENTITY and NOTARY_PROFILE override the certificate and the profile name.
set -euo pipefail
here=${0:A:h}
name="Kkul"
config=release
release=0
[[ " $* " == *" --debug "* ]] && config=debug
[[ " $* " == *" --release "* ]] && { release=1; config=release; }
official=0
[[ " $* " == *" --official "* || -n "${KKUL_OFFICIAL_ONLY:-}" && "${KKUL_OFFICIAL_ONLY:-}" != 0 ]] && official=1
(( release )) && official=1
# Package.swift reads this: the private course stays out.
(( official )) && export KKUL_OFFICIAL_ONLY=1
# A release builds in its own folder, so it never fights an everyday build for the same files;
# so does an official-only build, whose package has one target fewer.
if (( release )); then scratch="$HOME/Library/Developer/$name/release-build"
elif (( official )); then scratch="$HOME/Library/Developer/$name/official-build"
else scratch="$HOME/Library/Developer/$name/build"; fi
scratch="${KKUL_SCRATCH:-$scratch}"
# Kiwi's framework (not in git): fetched once, pinned and checksummed.
[[ -d "$here/Vendor/Kiwi.xcframework" ]] || "$here/tools/fetch-kiwi.sh"

identity="${SIGN_IDENTITY:-}"
notarize=0
if (( release )); then
  # Only a Developer ID certificate can be notarized. Without one, the release is signed ad hoc.
  if [[ -z "$identity" && " $* " != *" --ad-hoc "* ]]; then
    identity=$(security find-identity -v -p codesigning 2>/dev/null | grep -m1 -o '"Developer ID Application: [^"]*"' | tr -d '"' || true)
  fi
  [[ " $* " == *" --ad-hoc "* ]] && identity=
  if [[ -n "$identity" ]]; then
    notarize=1
    profile="${NOTARY_PROFILE:-kkul-notary}"
    # Check the notary credentials now, not after a long build.
    xcrun notarytool history --keychain-profile "$profile" > /dev/null 2>&1 \
      || { echo "no notary credentials under the profile \"$profile\"; see the top of build.sh (or add --ad-hoc)"; exit 1; }
  else
    identity=-
    echo "no Developer ID certificate: making an ad hoc release (people allow it once in Privacy & Security)"
  fi
else
  # Sign with your Apple Development certificate when you have one (Xcode >
  # Settings > Accounts). Otherwise sign ad hoc, which is fine for your own Mac.
  if [[ -z "$identity" ]]; then
    identity=$(security find-identity -v -p codesigning 2>/dev/null | grep -m1 -o '"Apple Development: [^"]*"' | tr -d '"' || true)
  fi
  [[ -n "$identity" ]] || identity=-
fi

build_args=(-c "$config" --package-path "$here" --scratch-path "$scratch")
(( release )) && build_args+=(--arch arm64 --arch x86_64)
build_log=$(mktemp)
build_ok=1
swift build "${build_args[@]}" > "$build_log" 2>&1 || build_ok=0
grep -E "error|warning|Build complete" "$build_log" | grep -v "^\[" || true
rm -f "$build_log"
[[ "$build_ok" == 1 ]] || { echo "build failed"; exit 1; }
if (( release )); then bin="$scratch/apple/Products/Release/$name"; else bin="$scratch/$config/$name"; fi
[[ -x "$bin" ]] || { echo "build failed"; exit 1; }
# swift build can report success while an edited file failed to compile. Catch that.
stale=$(find "$here/Sources" $( (( official )) || [[ ! -d "$here/Private" ]] || echo "$here/Private") -name '*.swift' -newer "$bin" | head -1)
if [[ -n "$stale" ]]; then
  echo "build failed: binary is older than $stale"
  swift build "${build_args[@]}" 2>&1 | grep -E "error" | head -20
  exit 1
fi

# An official-only binary never names the private course: not its module, its names (the words in
# Private/leak-words.txt, when that file is there), or its videos.
leak="PrivateCourse|CourseInfo|CourseNames"
[[ -f "$here/Private/leak-words.txt" ]] && leak+="|$(paste -sd'|' "$here/Private/leak-words.txt")"
if (( official )) && strings -a "$bin" | grep -qiE "$leak"; then
  echo "build failed: the official-only binary still contains the private course"
  exit 1
fi

if (( release )); then
  dist="$HOME/Library/Developer/$name/dist"
  app="$dist/$name.app"
else
  app="${KKUL_APP:-$HOME/Applications/$name.app}"
fi
mkdir -p "${app:h}"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/$name"
sed -e "s/__BUILD__/$(date +%Y%m%d%H%M)/" "$here/Info.plist.in" > "$app/Contents/Info.plist"
# The icon and accent color: Icon/AppIcon.icon + Icon/Colors.xcassets -> Resources/Assets.car + AppIcon.icns, rebuilt when they changed.
if [[ -d "$here/Icon/AppIcon.icon" ]]; then
  car="$here/Resources/Assets.car"
  if [[ ! -f "$car" || -n "$(find "$here/Icon/AppIcon.icon" "$here/Icon/Colors.xcassets" -newer "$car" | head -1)" ]]; then
    "$here/tools/make_icon.sh"
  fi
  cp -X "$car" "$here/Resources/AppIcon.icns" "$app/Contents/Resources/"
fi
# The grammar trail's scenes and ground strips (tools/trail/make-art.py).
[[ -d "$here/Resources/Trail" ]] && cp -R "$here/Resources/Trail" "$app/Contents/Resources/"
# Kkul's license and the licenses of what's linked in (Kiwi), shipped with every copy.
cp -X "$here/LICENSE" "$app/Contents/Resources/"
cp -R "$here/Licenses" "$app/Contents/Resources/"
xattr -cr "$app"

if (( ! release )); then
  codesign --force --sign "$identity" "$app" 2>&1 | grep -v "replacing existing signature" || true
  echo "installed $app ($( (( official )) && echo official-only || echo "with the private course"), signed: ${identity})"
  if [[ " $* " == *" --open "* ]]; then
    osascript -e "quit app \"$name\"" 2>/dev/null || true
    sleep 0.5
    open "$app"
  fi
  exit 0
fi

if (( notarize )); then
  # Hardened runtime and a secure timestamp, which notarization requires.
  codesign --force --options runtime --timestamp --sign "$identity" "$app"
else
  codesign --force --sign - "$app"
fi
codesign --verify --strict --verbose=2 "$app"

version=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$app/Contents/Info.plist")
dmg="$dist/$name-$version.dmg"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
cp -R "$app" "$stage/"
ln -s /Applications "$stage/Applications"
if (( ! notarize )); then
  cat > "$stage/If $name won't open.txt" <<EOF
$name is free and isn't notarized by Apple, so the first time you open it macOS says
it can't verify it. To open it anyway:

1. Drag $name to Applications.
2. Open $name. When macOS stops it, click Done.
3. Open System Settings > Privacy & Security, scroll down, and click Open Anyway next to $name.
4. Click Open Anyway again and enter your password. From then on it opens normally.

Or, in Terminal:  xattr -dr com.apple.quarantine /Applications/$name.app

After you update $name, hover lookup needs Accessibility again: in System Settings >
Privacy & Security > Accessibility, remove $name with the minus button, then turn it on
again when $name asks.
EOF
fi
rm -f "$dmg"
hdiutil create -quiet -volname "$name" -srcfolder "$stage" -fs HFS+ -format UDZO "$dmg"

if (( ! notarize )); then
  echo "released $dmg (version $version, signed ad hoc, not notarized)"
  echo "attach it to a GitHub release:  gh release create v$version \"$dmg\" --title \"$name $version\""
  exit 0
fi

codesign --force --timestamp --sign "$identity" "$dmg"

echo "notarizing $dmg (this takes a few minutes)"
notary_log=$(mktemp)
xcrun notarytool submit "$dmg" --keychain-profile "$profile" --wait | tee "$notary_log"
submission=$(grep -m1 -E '^\s*id:' "$notary_log" | awk '{print $2}')
if ! grep -qE '^\s*status: Accepted' "$notary_log"; then
  rm -f "$notary_log"
  echo "notarization failed; Apple's log:"
  [[ -n "$submission" ]] && xcrun notarytool log "$submission" --keychain-profile "$profile"
  exit 1
fi
rm -f "$notary_log"

# The ticket goes in the DMG, so it opens without a network check.
xcrun stapler staple "$dmg"
xcrun stapler validate "$dmg"
spctl --assess --type open --context context:primary-signature --verbose "$dmg"
echo "released $dmg (version $version, signed: ${identity})"
