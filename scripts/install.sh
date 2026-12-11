#!/bin/sh
# curl -fsSL https://raw.githubusercontent.com/lostintangent/tern/main/scripts/install.sh | sh
set -euf

fail() {
    printf 'Tern installation failed. %s\n' "$1" >&2
    exit 1
}

is_tern() {
    codesign --verify --strict -R='identifier "dev.tern.cli"' "$1" 2>/dev/null
}

install_tern() {
    [ "$(uname -s)" = Darwin ] && [ "$(/usr/sbin/sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ] ||
        fail "Tern needs a Mac with Apple silicon."
    macos=$(sw_vers -productVersion)
    [ "${macos%%.*}" -ge 27 ] || fail "Tern needs macOS 27 or newer. This Mac runs $macos."

    repo=https://github.com/lostintangent/tern
    folder=${TERN_INSTALL_DIR:-"$HOME/.local/bin"}
    target=$folder/tern
    if [ -e "$target" ] || [ -L "$target" ]; then
        [ -f "$target" ] && [ ! -L "$target" ] && is_tern "$target" ||
            fail "Something else is at $target. Set TERN_INSTALL_DIR to another folder."
    fi

    version=${TERN_VERSION:-}
    if [ -z "$version" ]; then
        # With no stable release yet, GitHub redirects /latest to the releases index.
        latest=$(curl -fsS -o /dev/null -w '%{redirect_url}' "$repo/releases/latest") ||
            fail "Couldn’t check GitHub for a release."
        case "$latest" in
            "$repo"/releases/tag/v*) version=${latest##*/} ;;
            "$repo"/releases) version=main ;;
            *) fail "Couldn’t identify the latest release. Set TERN_VERSION to a tag or main." ;;
        esac
    fi

    mkdir -p "$folder" || fail "Choose a writable directory with TERN_INSTALL_DIR."
    work=$(mktemp -d "$folder/.tern-install.XXXXXXXX")
    # macOS sh can otherwise return success on an unset variable with an EXIT trap.
    installed=
    trap 'rm -rf "$work"; [ -n "$installed" ] || exit 1' EXIT
    trap 'exit 1' HUP INT TERM
    if [ "$version" = main ]; then
        xcrun --find swift >/dev/null 2>&1 && xcrun --find git >/dev/null 2>&1 ||
            fail "Building Tern needs Swift 6.4 and Git. Run xcode-select --install and try again."
        echo "Building Tern from main with Swift…"
        git clone --quiet --depth 1 --branch main "$repo.git" "$work/source" </dev/null ||
            fail "Couldn’t download the source."
        "$work/source/scripts/build.sh" </dev/null || fail "Couldn’t build Tern. Check the output above and make sure you have Swift 6.4 or newer."
        binary=$work/source/.build/dist/tern
    else
        version=${version#v}
        case "$version" in
            ''|*[!0-9A-Za-z.+-]*) fail "Use a version such as v0.1.0 or main." ;;
        esac
        echo "Downloading Tern ${version}…"
        url=$repo/releases/download/v$version/tern-macos.zip
        curl -fsSL "$url" -o "$work/tern.zip" && curl -fsSL "$url.sha256" -o "$work/checksum" ||
            fail "Couldn’t download Tern $version and its checksum."
        expected=$(awk 'NR == 1 { print $1 }' "$work/checksum")
        [ -n "$expected" ] && [ "$(shasum -a 256 "$work/tern.zip" | awk '{ print $1 }')" = "$expected" ] ||
            fail "The archive didn’t match its SHA-256 checksum."
        ditto -x -k "$work/tern.zip" "$work/release" || fail "Couldn’t unpack Tern."
        binary=$work/release/tern
    fi

    [ -f "$binary" ] && [ ! -L "$binary" ] && is_tern "$binary" || fail "Invalid Tern signature."
    actual=$("$binary" --version </dev/null) || fail "Couldn’t run the new executable."
    [ "$version" = main ] || [ "$actual" = "tern $version" ] || fail "Unexpected version $actual."
    # The temporary directory and target share a filesystem, so replacement is atomic.
    mv -f "$binary" "$target" || fail "Couldn’t install at $target."
    installed=yes
    echo "Installed $actual at $target."
    case ":$PATH:" in
        *":$folder:"*)
            first=$(command -v tern || true)
            [ "$first" = "$target" ] || echo "Another tern comes first on your PATH at $first."
            ;;
        *) printf 'To use tern in this shell, run\n  export PATH="%s:$PATH"\n' "$folder" ;;
    esac
}

# Read the complete installer before doing any work when piped to sh.
install_tern
