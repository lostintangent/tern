#!/bin/bash
# Build the binary once. A release signs and packages this same executable.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product tern --force-resolved-versions
bin=$(swift build -c release --show-bin-path)/tern
out=.build/dist
mkdir -p "$out"
dsymutil "$bin" -o "$out/tern.dSYM"
cp "$bin" "$out/tern"
strip -Sx "$out/tern"
codesign --force --sign - --identifier dev.tern.cli --options runtime "$out/tern"
codesign --verify --strict "$out/tern"
segedit "$out/tern" -extract __TEXT __install_sh .build/embedded-install.sh
cmp scripts/install.sh .build/embedded-install.sh
"$out/tern" --version
