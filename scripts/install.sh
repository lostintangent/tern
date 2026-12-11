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

# Compare numeric components, then prerelease identifiers. A stable release sorts last.
newer() {
    /usr/bin/jq -nr --arg next "$1" --arg current "$2" '
        def version:
            capture("^(?<core>[0-9]+\\.[0-9]+\\.[0-9]+)(-(?<pre>[a-zA-Z0-9.-]+))?(\\+.*)?$")
            | [(.core | split(".") | map(tonumber)), (.pre == null),
               ((.pre // "") | split(".") | map(if test("^[0-9]+$") then tonumber else . end))];
        ($next | version) > ($current | version)'
}

install_tern() {
    [ "$(uname -s)" = Darwin ] && [ "$(/usr/sbin/sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ] ||
        fail "Tern needs a Mac with Apple silicon."
    macos=$(sw_vers -productVersion)
    [ "${macos%%.*}" -ge 27 ] || fail "Tern needs macOS 27 or newer. This Mac runs $macos."

    releases=https://github.com/lostintangent/tern/releases
    folder=${TERN_INSTALL_DIR:-"$HOME/.local/bin"}
    target=$folder/tern
    current=${TERN_CURRENT:-}
    case "$target" in
        */Cellar/*) fail "Use Homebrew to update this copy of Tern." ;;
    esac
    if [ -e "$target" ] || [ -L "$target" ]; then
        [ -f "$target" ] && [ ! -L "$target" ] && is_tern "$target" ||
            fail "Something else is at $target. Set TERN_INSTALL_DIR to another folder."
    fi

    version=${TERN_VERSION:-}
    if [ -z "$version" ]; then
        # Follow the public release page, avoiding the GitHub API and its rate limits.
        latest=$(curl -fsS -o /dev/null -w '%{redirect_url}' "$releases/latest") ||
            fail "Couldn’t check GitHub for a release."
        case "$latest" in
            "$releases"/tag/v*) version=${latest#"$releases/tag/"} ;;
            "$releases") fail "No stable release is available yet." ;;
            *) fail "Couldn’t identify the latest release. Set TERN_VERSION to a release tag." ;;
        esac
    fi
    version=${version#v}
    case "$version" in
        ''|[!0-9]*|*[!0-9A-Za-z.+-]*) fail "Use a release version such as v0.1.0." ;;
    esac
    if [ -n "$current" ]; then
        case "$(newer "$version" "$current")" in
            true) ;;
            false) echo "Tern $current is up to date."; return ;;
            *) fail "Couldn’t compare $current with $version." ;;
        esac
    fi

    mkdir -p "$folder" || fail "Choose a writable directory with TERN_INSTALL_DIR."
    work=$(mktemp -d "$folder/.tern-install.XXXXXXXX")
    # macOS sh can otherwise return success on an unset variable with an EXIT trap.
    installed=
    trap 'rm -rf "$work"; [ -n "$installed" ] || exit 1' EXIT
    trap 'exit 1' HUP INT TERM

    echo "Downloading Tern ${version}…"
    url=$releases/download/v$version/tern-macos.zip
    curl -fsSL "$url" -o "$work/tern.zip" && curl -fsSL "$url.sha256" -o "$work/checksum" ||
        fail "Couldn’t download Tern $version and its checksum."
    expected=$(awk 'NR == 1 { print $1 }' "$work/checksum")
    [ -n "$expected" ] && [ "$(shasum -a 256 "$work/tern.zip" | awk '{ print $1 }')" = "$expected" ] ||
        fail "The archive didn’t match its SHA-256 checksum."
    ditto -x -k "$work/tern.zip" "$work/release" || fail "Couldn’t unpack Tern."
    binary=$work/release/tern
    [ -f "$binary" ] && [ ! -L "$binary" ] && is_tern "$binary" || fail "Invalid Tern signature."
    actual=$("$binary" --version </dev/null) || fail "Couldn’t run the new executable."
    [ "$actual" = "tern $version" ] || fail "Unexpected version $actual."
    # The temporary directory and target share a filesystem, so replacement is atomic.
    mv -f "$binary" "$target" || fail "Couldn’t install at $target."
    installed=yes
    if [ -n "$current" ]; then
        echo "Updated Tern from $current to $version."
        echo "$releases/tag/v$version"
        return
    fi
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
