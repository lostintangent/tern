#!/bin/bash
# Turn the executable CI tested into a download. Leave the ad hoc signature in place
# without Apple credentials, and refuse to downgrade a partially configured release.
set -euo pipefail
cd "$(dirname "$0")/.."
binary=.build/dist/tern
tag=${RELEASE_TAG:-}
version=$("$binary" --version)
if [[ -n "$tag" && "$version" != "tern ${tag#v}" ]]; then
    echo "Tag $tag doesn't match $version" >&2
    exit 1
fi
[[ $(lipo -archs "$binary") == arm64 ]]
out=.build/archives
mkdir -p "$out"
archive="$out/tern-macos.zip"
signing="Signed ad hoc, without Apple notarization."
if [[ -n "${MACOS_SIGNING_CERTIFICATE:-}${MACOS_SIGNING_PASSWORD:-}${NOTARY_APPLE_ID:-}${NOTARY_APP_PASSWORD:-}" ]]; then
    : "${MACOS_SIGNING_CERTIFICATE:?}" "${MACOS_SIGNING_PASSWORD:?}" "${NOTARY_APPLE_ID:?}" "${NOTARY_APP_PASSWORD:?}"
    work=$(mktemp -d)
    keychain="$work/signing.keychain-db"
    trap 'security delete-keychain "$keychain" || true; rm -rf "$work"' EXIT
    password=$(openssl rand -hex 24)
    security create-keychain -p "$password" "$keychain"
    security unlock-keychain -p "$password" "$keychain"
    for issuer in DeveloperIDCA DeveloperIDG2CA; do
        curl -fsSL "https://www.apple.com/certificateauthority/$issuer.cer" -o "$work/$issuer.cer"
        security import "$work/$issuer.cer" -k "$keychain"
    done
    base64 --decode <<< "$MACOS_SIGNING_CERTIFICATE" > "$work/identity.p12"
    security import "$work/identity.p12" -k "$keychain" -P "$MACOS_SIGNING_PASSWORD" -T /usr/bin/codesign
    rm "$work/identity.p12"
    security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$keychain" >/dev/null
    identity=$(security find-identity -v -p codesigning "$keychain" | awk '/"Developer ID Application: / { print $2; exit }')
    : "${identity:?Missing Developer ID Application identity}"
    codesign --force --sign "$identity" --keychain "$keychain" --identifier dev.tern.cli --options runtime --timestamp "$binary"
fi
codesign --verify --strict "$binary"
ditto -c -k --norsrc --noextattr --noacl "$binary" "$archive"
if [[ -n "${identity:-}" ]]; then
    team=$(codesign -dv --verbose=4 "$binary" 2>&1 | sed -n 's/^TeamIdentifier=//p')
    result=$(xcrun notarytool submit "$archive" --apple-id "$NOTARY_APPLE_ID" --team-id "$team" \
        --password "$NOTARY_APP_PASSWORD" --wait --timeout 30m --output-format json)
    jq -e '.status == "Accepted"' <<< "$result"
    codesign --verify --strict -R=notarized --check-notarization "$binary"
    signing="Signed with Developer ID and notarized by Apple."
fi
ditto -c -k --norsrc --noextattr --noacl --keepParent .build/dist/tern.dSYM "$out/tern.dSYM.zip"
(cd "$out" && shasum -a 256 tern-macos.zip > tern-macos.zip.sha256)
echo "$version. $signing"
if [[ -n "${GITHUB_OUTPUT:-}" ]]; then echo "signing=$signing" >> "$GITHUB_OUTPUT"; fi
