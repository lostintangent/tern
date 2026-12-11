#!/bin/bash
# Exercise the release installer against the archive just packaged, without publishing it.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export TERN_INSTALL_DIR="$work/test bin"
export archives="$work/archives"
export tag="v$(.build/dist/tern --version | cut -d ' ' -f 2)"
export releases=https://github.com/lostintangent/tern/releases
export requests="$work/requests"
export redirect="$releases/tag/$tag"
unset TERN_VERSION TERN_CURRENT
mkdir "$archives"
cp .build/archives/tern-macos.zip{,.sha256} "$archives/"
cat > "$work/curl" <<'STUB'
#!/bin/sh
set -eu
case "$1" in
    -fsS) url=$6 ;;
    -fsSL) url=$2 ;;
    *) exit 1 ;;
esac
echo "$url" >> "$requests"
case "$url" in
    "$releases/latest") echo "$redirect" ;;
    "$releases/download/"v*/tern-macos.zip|"$releases/download/"v*/tern-macos.zip.sha256)
        cp "$archives/${url##*/}" "$4" ;;
    *) echo "Unexpected request to $url" >&2; exit 1 ;;
esac
STUB
chmod +x "$work/curl"
# Fail even if an installer tries to build from source and then ignores the error.
cat > "$work/unavailable" <<'STUB'
#!/bin/sh
echo "$0" >> "$requests"
exit 1
STUB
chmod +x "$work/unavailable"
for tool in swift swiftc xcrun git gh; do ln -s unavailable "$work/$tool"; done
export PATH="$work:$PATH"
target=$TERN_INSTALL_DIR/tern

expect_failure() {
    if sh scripts/install.sh; then
        echo "The installer unexpectedly succeeded" >&2
        exit 1
    fi
}

sh < scripts/install.sh
cmp .build/dist/tern "$target"
zip="$releases/download/$tag/tern-macos.zip"
printf '%s\n' "$releases/latest" "$zip" "$zip.sha256" | cmp - "$requests"
: > "$requests"
TERN_VERSION="$tag" sh scripts/install.sh
printf '%s\n' "$zip" "$zip.sha256" | cmp - "$requests"
: > "$requests"
# Run the embedded installer. An equal or older release should never fetch an archive.
"$target" update | grep -F 'is up to date.'
TERN_VERSION=0.0.0 "$target" update | grep -F 'is up to date.'
printf '%s\n' "$releases/latest" | cmp - "$requests"
: > "$requests"
TERN_CURRENT=0.0.0 sh scripts/install.sh | grep -F "Updated Tern from 0.0.0 to ${tag#v}."
printf '%s\n' "$releases/latest" "$zip" "$zip.sha256" | cmp - "$requests"
: > "$requests"
TERN_CURRENT=1.0.0-rc.10 TERN_VERSION=1.0.0-rc.2 sh scripts/install.sh | grep -F 'is up to date.'
TERN_CURRENT=1.0.0 TERN_VERSION=1.0.0-beta sh scripts/install.sh | grep -F 'is up to date.'
TERN_CURRENT=1.0.0 TERN_VERSION=1.bad expect_failure
[[ ! -s "$requests" ]]
redirect="$releases" expect_failure
TERN_VERSION=main expect_failure
printf '%s\n' "$releases/latest" | cmp - "$requests"
cmp .build/dist/tern "$target"
TERN_VERSION=v0.0.0-wrong expect_failure
echo corrupted >> "$archives/tern-macos.zip"
expect_failure
cmp .build/dist/tern "$target"
cp .build/archives/tern-macos.zip "$archives/"
mv "$target" "$work/original"
ln -s "$work/original" "$target"
expect_failure
[[ -L "$target" ]]
unlink "$target"
echo unrelated > "$target"
expect_failure
[[ $(cat "$target") == unrelated ]]
[[ -z $(find "$TERN_INSTALL_DIR" -name '.tern-install.*') ]]
