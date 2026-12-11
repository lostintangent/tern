#!/bin/bash
# Exercise the release installer against the archive just packaged, without publishing it.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export TERN_INSTALL_DIR="$work/test bin"
export archives="$work/archives"
export tag="v$(.build/dist/tern --version | cut -d ' ' -f 2)"
unset TERN_VERSION
mkdir "$archives"
cp .build/archives/tern-macos.zip{,.sha256} "$archives/"
cat > "$work/curl" <<'STUB'
#!/bin/sh
set -eu
url=https://github.com/lostintangent/tern/releases
case "$*" in
    *"$url/latest") echo "$url/tag/$tag" ;;
    *"$url/download/"*) cp "$archives/${2##*/}" "$4" ;;
    *) exit 1 ;;
esac
STUB
chmod +x "$work/curl"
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
TERN_VERSION="$tag" sh scripts/install.sh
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
