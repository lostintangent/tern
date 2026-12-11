<p align="center"><img src="docs/Tern-logo.png" width="240" alt="A fork-tailed tern with a small white plus and minus on its violet wing"></p>

# Tern

Tern is a little file browser for your terminal, built for that moment when your coding agent says it’s done and you want to see what it actually did 👀

You can explore a project, flip over to just the files that changed, and see the diff as you move through them. And when you spot a sentence in the README that you’d *never* write, you can fix it right where you found it.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/hero-dark.png">
  <img src="docs/hero-light.png" alt="Tern reviewing seven changed files in a trail map project. The tree shows additions and deletions beside each filename, and the README diff picks out the words that changed.">
</picture>

> 🐦 Tern is written in Swift and built on [Starling](https://github.com/lostintangent/starling), the terminal UI framework behind the [Toy Box CLI](https://github.com/lostintangent/toy-box-cli). It picks up your terminal’s colors, so it’ll feel right at home in [Mutation](https://github.com/lostintangent/mutation) or whichever terminal you love.

## Take it for a spin

On an Apple silicon Mac running macOS 27 or newer, you can install Tern with one command.

```sh
curl -fsSL https://raw.githubusercontent.com/lostintangent/tern/main/scripts/install.sh | sh
```

The [installer](scripts/install.sh) downloads the [latest Mac binary](https://github.com/lostintangent/tern/releases/latest), checks its SHA-256 checksum, signature and version, then puts `tern` in `~/.local/bin`. You don’t need Swift or Xcode to install it.

To update, run `tern update` or press `u` in Tern. If there’s a newer release, Tern installs it and offers to restart. It only checks when you ask. If you installed 0.1.0, run the install command above once to get the updater.

Open your project and try one of these.

```sh
tern              # Browse the project
tern --changes    # Jump straight to the review
tern README.md    # Open a particular file
```

If your shell can’t find `tern`, run `export PATH="$HOME/.local/bin:$PATH"` or use `~/.local/bin/tern` directly. If you already have another tool called `tern`, you can [choose a different folder](docs/development.md#installing-tern).

## A few things to try

- **See where the work went.** A collapsed folder rolls up its line counts. Expand it to see what changed inside, or hit `c` to tuck away everything that didn’t change. Press `i` to peek at Git-ignored files in gray.
- **Read a change in context.** Press `n` and `p` to hop between changed files, `[` and `]` to jump between hunks, and `d` to see the whole file around the line you’re on. Looking for a particular phrase? Press `f`.
- **Read Markdown as you write it.** Headings, links, tasks and inline code stand out in both tabs. Tern also highlights code in fenced blocks and files, including Swift, JavaScript, TypeScript and JSON.
- **Make that last little edit.** Click a word in **Diff** or **File** and start typing. A purple rule marks your line. In a diff, you can change additions and surrounding text. Deleted lines stay read-only. Click a line number to select it, then press \`e\` to put the cursor there.
- **Keep your place.** Click the tabs or press \`Ctrl-O\` while typing. Both tabs share your edits, selection and undo history. Even a change outside the original diff comes along. \`Ctrl-S\` saves the file and keeps your tab open. Press \`z\` while browsing to zoom the pane.
- **Leave it open beside your agent.** Tern listens for file changes on your Mac. If someone else saves the file while you’re typing, Tern keeps your draft open and lets you copy it.
- **Follow your hands.** Scroll either pane, drag the divider, right-click a file or a line, or click the shortcuts along the bottom. In a narrow split, the tree steps aside when you open a file. Press `Esc` to bring it back.

<details>
<summary>All the keys</summary>

| Key | Action |
| --- | --- |
| ↑ ↓ or j k | Move through files or lines |
| ← → or h l | Go to a parent, expand a folder, or open a file |
| Enter, Tab, Esc | Open, change panes, or go back |
| / | Filter paths. Enter keeps the filter and Esc clears it |
| c | Switch between all files and changes |
| i | Show or hide Git-ignored paths in Files |
| n p | Next or previous changed file |
| [ ] | Previous or next diff hunk |
| d | Switch between diff and file near the same line |
| f | Find matching lines in the current view. Use ↑ ↓ to navigate and Enter to return to the line |
| e, E | Put the cursor here or in File |
| Ctrl-O | Switch between Diff and File while typing |
| Ctrl-S, Ctrl-Z, Ctrl-Y | Save, undo, redo |
| y | Copy the path in the tree or the selected line in Diff or File |
| g G | First or last row |
| z | Zoom the review pane |
| r | Refresh now |
| u | Check for updates and install a newer release |
| ? | Show shortcuts |
| q | Quit while browsing |

</details>

## What’s in the diff?

Tern asks Git to compare your working tree with `HEAD`. You see staged and unstaged work together, plus untracked files as additions. There’s no staging or committing in Tern. You can even open a folder that’s never seen Git.

Tern previews UTF-8 files up to 2 MiB and patches up to 3 MiB. You can edit text up to 256 KiB. Saves preserve LF or CRLF line endings. Mixed endings stay read-only, and Tern skips binary content and symbolic links.

## Why Tern?

There’s already a [Thrush](https://github.com/lostintangent/thrush) in the terminal and a [Starling](https://github.com/lostintangent/starling) drawing the interface. A bird with a fork in its tail seemed like a pretty good fit for a Git tool 🐦

[Building, testing and releasing Tern](docs/development.md) · [MIT license](LICENSE)
