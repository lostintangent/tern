# Working on Tern

Tern is a Swift 6.4 package for macOS 27. [Starling](https://github.com/lostintangent/starling) is its only package dependency. SwiftPM records the revision in `Package.resolved`.

## Installing Tern

Run `scripts/install.sh` to install the latest stable binary. It reads GitHub’s public `/releases/latest` redirect and downloads the archive and checksum directly from the tag’s release page. This avoids GitHub API rate limits. Set `TERN_INSTALL_DIR` to choose a directory or `TERN_VERSION` to pin a release or prerelease and skip the redirect.

```sh
TERN_INSTALL_DIR="$HOME/bin" TERN_VERSION=v0.1.0 scripts/install.sh
```

The installer leaves your shell configuration alone. It refuses to replace symlinks or another program named `tern`. It checks the archive’s SHA-256 checksum, verifies the executable’s signature and runs it with `--version` before moving it into place. If the release is unavailable, the installer stops and leaves your current copy intact. To uninstall the default copy, remove `~/.local/bin/tern`.

`tern update` and the in-app update action run the copy of the installer embedded in the executable. Both compare release versions before downloading anything beyond the redirect. They replace the running binary at its resolved path only for a newer version. A pinned `TERN_VERSION` can select a newer prerelease. To run the source tree for development, use `swift run tern .`.

## Finding your way around

[`Sources/Tern`](../Sources/Tern) follows the app. `main.swift` reads the command line. `Tern.swift` arranges the panes and `Workspace.swift` owns their shared selection and refresh. `Project` holds the file tree, Git queries and file events. `Review` owns the reader, diff and find. `Editor` keeps the draft and handles saving. `Design` holds the terminal palette, shortcuts and dialogs.

A change to a project arrives through macOS file events. Git and file reads run away from the frame loop. The view requests a preview for a path and project generation so a slow response can’t land on a different selection. The editor holds its original bytes until save. An external change defers refresh until editing ends.

Diff and File share one Starling list and one draft. Clicking text puts an editor in that row. The other rows keep their views while scrolling. Switching tabs reuses the same Git patch and working file. The draft tracks edits, joined lines and undo history by source line, so a row can move between tabs without losing the selection. A File edit between hunks gets a temporary row in Diff until you save.

Tern keeps the original text, including tabs, even when it displays a line differently. Git’s deleted lines and hunk headers never enter the saved text. On save, Tern checks the original bytes, writes the reconstructed file and asks Git for a fresh diff.

[StarlingSyntax](https://github.com/lostintangent/starling) supplies the tokens. Tern styles the source with the terminal palette, including words marked by Git and Find. The editor sees only the current row, so its `.lineStyle` closure uses the document state before that line. The two sides of a diff can have different fences or block comments. Tern reads the old side when it loads a patch and keeps the affected deletion states. While typing, an edit that changes line breaks or the next line’s state updates the syntax document.

## Running the tests

```sh
swift package resolve --force-resolved-versions
scripts/test.sh
swift run tern --changes .
```

The test script locates Swift Testing’s macro plugin with the Command Line Tools. With full Xcode, `swift test` works too. Swift Testing uses temporary repositories for Git and save behavior. StarlingTesting drives the views directly and runs the executable in a pseudo-terminal for the whole review, save and conflict flow.

## Building and releasing

CI runs tests and makes release archives in parallel on Apple silicon with Xcode 27.2. Pull requests and pushes to `main` skip CI for documentation and image changes alone. To make and check the archives locally, run `scripts/build.sh`, `scripts/package.sh` and `scripts/test-install.sh` in order.

The jobs reuse SwiftPM checkouts, manifests and build products from `main`. An exact match on toolchain, architecture, package files, embedded installer and source trees skips compilation. Otherwise SwiftPM builds incrementally against the same pinned dependency. Tests and installer checks always run. Bump the cache version in `ci.yml` when changing compiler settings.

For a release, set the version in `Sources/Tern/main.swift`, push the commit to `main`, then push an annotated tag such as `v0.1.0` on that commit. A tag with a hyphen marks a prerelease.

Use `Tern 0.1.0` as the tag subject for that version. After a blank line, write short bullets under `## New Features` and `## Bugs/Polish`. Include only the sections that apply. Describe what people can do or what changed for them. Keep installation instructions in the README. Use `git tag -a --cleanup=whitespace` to preserve Markdown headings.

**Release** uses the tag body as the GitHub release notes and adds a link to the Starling revision. The Actions summary records the signing status. The workflow waits for successful CI on that exact commit, checks the version against the tag and verifies the ZIP checksum. It publishes `tern-macos.zip`, its SHA-256 checksum and the dSYM archive. A manual run, such as `gh workflow run release.yml --ref main`, stops before publishing.

CI retains its archives for 30 days. If CI was skipped or the artifact expired, run `gh workflow run ci.yml --ref v0.1.0` with the intended tag and retry the original Release run. Release never compiles Tern or takes artifacts from pull requests.

By default the binary carries an ad hoc signature. For Apple signing, configure the repository secrets `MACOS_SIGNING_CERTIFICATE` (a base64-encoded Developer ID Application p12), `MACOS_SIGNING_PASSWORD`, and `NOTARY_APP_PASSWORD`, plus the repository variable `NOTARY_APPLE_ID`. The release runner imports the identity into a temporary keychain, signs with the hardened runtime, submits the archive for notarization, and verifies the ticket. Partial credentials fail packaging.
