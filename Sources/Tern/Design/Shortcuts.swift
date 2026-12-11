import Starling

struct Hint: View {
    let key: String
    let label: String
    let action: @MainActor () -> Void
    @Environment(\.theme) private var theme

    init(_ key: String, _ label: String, _ action: @escaping @MainActor () -> Void) {
        self.key = key
        self.label = label
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text("\(Text(key).bold().foregroundStyle(theme.accent)) \(label)").foregroundStyle(theme.muted, hovered: .default)
        }
    }
}

struct Shortcuts: View {
    let workspace: Workspace
    @Environment(\.theme) private var theme
    @Environment(\.size.columns) private var width
    @Environment(\.quit) private var quit

    var body: some View {
        HStack(spacing: 2) {
            if let error = workspace.error {
                Text(error).foregroundStyle(theme.red)
                Hint("r", "Retry") { workspace.refresh += 1 }
            } else if let notice = workspace.notice {
                Text(notice).foregroundStyle(theme.green)
            } else if workspace.focus.current == .find {
                Hint("Enter", "Go to line", workspace.endFind)
                Hint("Esc", "Close", workspace.endFind)
            } else if workspace.focus.current == .search {
                Hint("Enter", "Keep filter") { workspace.finishSearch(clear: false) }
                Hint("Esc", "Clear") { workspace.finishSearch(clear: true) }
            } else {
                if workspace.focus.current == .review {
                    Hint("Esc", "Files") { workspace.focus.current = .files }
                } else {
                    Hint("↵", "Open", workspace.enter)
                }
                if width >= 45 && workspace.project.branch != nil {
                    Hint("c", workspace.changesOnly ? "All files" : "Changes") { workspace.filter(!workspace.changesOnly) }
                }
                if width >= 57 {
                    if workspace.focus.current == .review { Hint("f", "Find", workspace.startFind) }
                    else { Hint("/", "Filter") { workspace.focus.current = .search } }
                }
                if width >= 70 && workspace.entry?.change != nil {
                    Hint("d", workspace.showsDiff ? "File" : "Diff") { workspace.showDiff(!workspace.showsDiff) }
                }
                if workspace.preview?.document?.editable == true { Hint("e", "Type", workspace.edit) }
                if width >= 86 && !workspace.project.changed.isEmpty {
                    Hint("n", "Next") { workspace.nextFile(1) }
                    Hint("p", "Prev") { workspace.nextFile(-1) }
                }
                if width >= 102 { Hint("r", "Refresh") { workspace.refresh += 1 } }
                if width >= 116 {
                    if workspace.focus.current == .files && !workspace.changesOnly && workspace.project.branch != nil {
                        Hint("i", workspace.showsIgnored ? "Hide ignored" : "Ignored", workspace.toggleIgnored)
                    } else { Hint("z", "Zoom", workspace.zoom) }
                }
            }
            Spacer()
            if workspace.focus.current != .search && workspace.focus.current != .find {
                Hint("?", "Keys") { workspace.present(.shortcuts) }
                if width >= 55 { Hint("q", "Quit", quit) }
            }
        }
        .lineLimit(1).padding(.horizontal, 2).frame(height: 1).background(theme.raised)
    }
}

struct Dialog: View {
    let workspace: Workspace
    @Environment(\.theme) private var theme
    @Environment(\.size) private var size

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            if workspace.dialog == .update {
                UpdateDialog(workspace: workspace)
            } else if workspace.dialog == .discard {
                Text("Save your changes?").bold().foregroundStyle(theme.gold)
                Text(workspace.draft?.document.path.visible ?? "").lineLimit(1).truncationMode(.head)
                HStack(spacing: 2) {
                    Hint("s", "Save", workspace.save)
                    Hint("d", "Discard", workspace.leaveEditor)
                    Hint("Esc", "Back", workspace.dismiss)
                }
            } else {
                HStack {
                    Text("Tern").bold().foregroundStyle(theme.accent)
                    Text("  Keyboard shortcuts").bold()
                    Spacer()
                    Hint("Esc", "Close", workspace.dismiss)
                }
                VStack(alignment: .leading) {
                    pair("↑ ↓  j k", "Move through files or lines")
                    pair("← →  h l", "Parent, expand or open")
                    pair("Enter  Tab", "Open or switch panes")
                    pair("/  f", "Filter paths or find text")
                    pair("c  i", "Changes only or toggle ignored")
                    pair("n  p", "Next or previous changed file")
                    pair("[  ]", "Previous or next hunk")
                    pair("d", "Switch diff and file")
                    pair("e  E", "Type here or in File")
                    pair("⌃O", "Switch tabs while typing")
                    pair("⌃S  ⌃Z  ⌃Y", "Save, undo, redo")
                    pair("y", "Copy path or selected line")
                    pair("z  r  q", "Zoom, refresh, quit")
                }
                Hint("u", "Check for Updates…", workspace.checkForUpdates)
            }
        }
        .padding(.horizontal, 2).padding(.vertical, 1)
        .frame(width: max(1, min(size.columns - 2, 54)), alignment: .leading)
        .background(theme.raised).focused(workspace.focus, equals: .dialog)
    }

    private func pair(_ keys: String, _ action: String) -> some View {
        HStack {
            Text(keys).foregroundStyle(theme.accent).frame(width: 14, alignment: .leading)
            Text(action)
        }.lineLimit(1)
    }
}
