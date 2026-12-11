import Starling

struct FileTree: View {
    let workspace: Workspace
    let width: Int
    @Environment(\.theme) private var theme
    @Environment(\.size) private var size

    var body: some View {
        VStack(alignment: .leading) {
            heading
            filters
            if !workspace.rows.isEmpty {
                List(workspace.rows, selection: Bindable(workspace).selected) { row in
                    FileRow(workspace: workspace, row: row, width: width, theme: theme)
                }
                .focused(workspace.focus, equals: .files)
            } else {
                empty
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .focused(workspace.focus, equals: .files)
            }
            if size.rows >= 12 { totals }
        }
        .frame(width: width)
        .background(theme.panel)
    }

    private var heading: some View {
        HStack(spacing: 1) {
            Text("⊤").bold().foregroundStyle(theme.accent)
            Text(workspace.repository.root.lastPathComponent.visible).bold().truncationMode(.middle)
            Spacer()
            if workspace.scanning { ProgressView() }
            if let branch = workspace.project.branch, width >= 26 {
                Text("⑂ \(branch.visible)").foregroundStyle(theme.muted).truncationMode(.middle)
                    .frame(maxWidth: width / 2, alignment: .trailing)
                    .onTapGesture { workspace.copy(branch) }
            }
        }
        .padding(.horizontal, 2).lineLimit(1).frame(height: size.rows < 18 ? 1 : 3)
    }

    @ViewBuilder private var filters: some View {
        HStack {
            if workspace.focus.current == .search || !workspace.query.isEmpty {
                Text(" /").bold().foregroundStyle(theme.accent)
                TextField("Filter paths", text: Bindable(workspace).query)
                    .focused(workspace.focus, equals: .search)
                Button(" × ") { workspace.navigate { workspace.finishSearch(clear: true) } }.foregroundStyle(theme.muted)
            } else {
                theme.tab("Files", selected: !workspace.changesOnly) { workspace.navigate { workspace.filter(false) } }
                if workspace.project.branch != nil {
                    theme.tab("Changes \(workspace.project.changed.count)", selected: workspace.changesOnly) {
                        workspace.navigate { workspace.filter(true) }
                    }
                }
                Spacer()
                Button(width >= 32 ? "/ Filter " : "/ ") { workspace.navigate { workspace.focus.current = .search } }
                    .foregroundStyle(theme.muted, hovered: theme.accent)
            }
        }
        .lineLimit(1).padding(.horizontal, 1).frame(height: 1)
        .padding(.bottom, size.rows < 18 ? 0 : 1)
    }

    @ViewBuilder private var empty: some View {
        if workspace.scanning { ProgressView() }
        else if !workspace.query.isEmpty {
            Button("Clear filter") { workspace.navigate { workspace.finishSearch(clear: true) } }.foregroundStyle(theme.accent)
        } else if workspace.changesOnly {
            VStack(spacing: 1) {
                Text("✓ No changes").foregroundStyle(theme.green)
                Button("Show all files") { workspace.navigate { workspace.filter(false) } }
            }
        } else {
            Text("Empty folder").foregroundStyle(theme.muted)
        }
    }

    private var totals: some View {
        let project = workspace.project
        let count = project.changed.count
        return HStack {
            Text(project.branch == nil ? "\(project.fileCount) files" : count == 0 ? "Clean" : "\(count) changed")
                .foregroundStyle(theme.muted)
            Spacer()
            if count > 0 { theme.stats(project.totals).bold() }
        }
        .lineLimit(1).padding(.horizontal, 2).frame(height: size.rows < 20 ? 1 : 3)
        .onTapGesture { workspace.navigate { workspace.filter(!workspace.changesOnly) } }
    }
}

private struct FileRow: View {
    let workspace: Workspace
    let row: Entry
    let width: Int
    let theme: Theme

    var body: some View {
        let selected = row.id == workspace.selected
        let active = selected && workspace.focus.current == .files
        let indent = min(row.depth * 2, max(0, width - 23))
        HStack {
            Text(active ? "▌" : " ").bold().foregroundStyle(theme.accent)
            if indent > 0 { Text(String(repeating: " ", count: indent)) }
            if row.folder {
                Text(workspace.isOpen(row) ? " ▾ " : " ▸ ")
                    .foregroundStyle(row.ignored ? theme.muted : theme.folder)
            } else if let kind = row.change?.kind {
                Text(" \(kind.rawValue) ").bold().foregroundStyle(theme.status(kind))
            } else { Text("   ") }
            let name = row.name.visible
            let match = workspace.query.isEmpty ? nil : TextMatch(workspace.query, in: name)
            Text(name, highlighting: match) { $0.bold().foregroundStyle(theme.gold) }
                .bold(selected || row.folder)
                .foregroundStyle(row.ignored ? theme.muted : row.folder && !selected ? theme.folder : .default)
                .dim(row.ignored && theme.muted == .default)
                .truncationMode(.middle)
            Spacer(minLength: 1)
            if let change = row.change {
                theme.stats(change.counts, zeros: false).layoutPriority(1)
            } else if row.folder && row.changes > 0 {
                if !workspace.isOpen(row) && width >= 32 {
                    theme.stats(row.counts, zeros: false).layoutPriority(1)
                } else {
                    Text("\(row.changes)").foregroundStyle(theme.muted)
                }
            }
        }
        .lineLimit(1).padding(.trailing, 2)
        .frame(height: 1)
        .onTapGesture {
            workspace.navigate {
                if selected && !row.folder { workspace.enter() }
                else {
                    workspace.open(row)
                    if width < 75 && !row.folder && width == terminalWidth { workspace.enter() }
                }
            }
        }
        .background(selected ? (active ? theme.selection : theme.raised) : theme.panel)
        .contextMenu {
            if row.folder {
                Button(workspace.isOpen(row) ? "Collapse" : "Expand") { workspace.navigate { workspace.open(row) } }
            } else {
                Button("View file") { workspace.navigate { workspace.open(row); workspace.showDiff(false); workspace.enter() } }
                if row.change != nil {
                    Button("View diff") { workspace.navigate { workspace.open(row); workspace.showDiff(true); workspace.enter() } }
                }
                if row.change?.kind != .deleted {
                    Button("Type here") { workspace.navigate { workspace.open(row); workspace.edit() } }.keyboardShortcut("e")
                }
            }
            Divider()
            Button("Copy path") { workspace.copy(row.id) }.keyboardShortcut("y")
        }
    }

    @Environment(\.size.columns) private var terminalWidth
}
