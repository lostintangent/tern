import Starling

struct ReviewPane: View {
    let workspace: Workspace
    let width: Int
    @Environment(\.theme) private var theme
    @Environment(\.size) private var size

    var body: some View {
        VStack(alignment: .leading) {
            if let entry = workspace.entry {
                heading(entry)
                if entry.folder {
                    folder(entry)
                } else {
                    if let find = workspace.find {
                        FindBar(workspace: workspace, find: find).padding(.bottom, size.rows < 18 ? 0 : 1)
                    } else { actions(entry) }
                    content(entry)
                        .focused(workspace.focus, equals: .review)
                    if size.rows >= 12 { location(entry) }
                }
            } else {
                Text(workspace.scanning ? "Reading project…" : workspace.rows.isEmpty ? "No files to review" : "Choose a file")
                    .foregroundStyle(theme.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: width)
    }

    private func heading(_ entry: Entry) -> some View {
        HStack(spacing: 1) {
            if width == size.columns {
                Button("‹ Files") { workspace.navigate { workspace.focus.current = .files } }.foregroundStyle(theme.accent)
            }
            let parent = entry.parent.isEmpty ? "" : entry.parent.visible.replacing("/", with: " / ") + " / "
            (Text(parent).foregroundStyle(theme.muted) + Text(entry.name.visible).bold())
                .truncationMode(.head)
                .onTapGesture { workspace.copy(entry.id) }
            if workspace.draft?.dirty == true { Text("●").foregroundStyle(theme.gold) }
            Spacer()
            if let change = entry.change {
                theme.stats(change.counts).bold().layoutPriority(1)
            }
        }
        .padding(.horizontal, 2).lineLimit(1).frame(height: size.rows < 18 ? 1 : 3)
    }

    private func actions(_ entry: Entry) -> some View {
        HStack {
            if entry.change != nil {
                theme.tab("Diff", selected: workspace.showsDiff) { workspace.showDiff(true) }
            }
            if entry.change?.kind != .deleted {
                theme.tab("File", selected: !workspace.showsDiff) { workspace.navigate { workspace.showDiff(false) } }
            }
            Spacer()
            if let draft = workspace.draft {
                Text("Ln \(draft.line)").foregroundStyle(theme.muted).padding(.trailing, 1)
            } else if let change = entry.change, width >= 42 {
                let status = change.from.map { "Renamed from \($0.visible)" } ?? change.kind.title
                Text(status).foregroundStyle(theme.status(change.kind)).truncationMode(.middle)
                    .padding(.trailing, 2)
            }
            if workspace.draft != nil {
                Button(action: workspace.save) {
                    Text(" ⌃S Save ").bold().foregroundStyle(theme.accent, hovered: .default).background(theme.raised)
                }
            } else if workspace.preview?.document?.editable == true {
                Button(action: workspace.edit) {
                    Text(" e Edit ").bold().foregroundStyle(theme.accent, hovered: .default).background(theme.raised)
                }
            }
        }
        .padding(.horizontal, 1).lineLimit(1).frame(height: 1)
        .padding(.bottom, size.rows < 18 ? 0 : 1)
    }

    @ViewBuilder private func content(_ entry: Entry) -> some View {
        if let preview = workspace.preview {
            if preview.lines.isEmpty {
                Text(preview.message ?? "Empty file").foregroundStyle(theme.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let draft = workspace.draft
                let diff = draft?.inline
                let rows = diff?.visibleRows ?? preview.lines
                let digits = max(3, String(max(preview.lines.last?.new ?? 0, preview.lines.last?.old ?? 0)).count)
                let double = workspace.showsDiff && width >= 55
                let selected = diff?.row ?? (workspace.focus.current == .review || workspace.find != nil ? workspace.line : nil)
                let needle = workspace.find?.text ?? ""
                let markdown = entry.name.lowercased().hasSuffix(".md")
                List(rows, selection: Bindable(workspace).line) { row in
                    let review = ReviewLine(line: diff?.display(row) ?? row, theme: theme, double: double,
                                            digits: digits, active: row.id == selected, needle: needle, markdown: markdown)
                    ReviewRow(workspace: workspace, review: review, width: width, editor: row.id == diff?.row ? draft : nil)
                }
                .scrollPosition(workspace.reviewScroll)
                .background {
                    // List unmounts rows far outside the viewport. Keep a keyboard
                    // target for the draft there so the next keystroke or paste
                    // brings the caret back. A mounted row has deeper focus.
                    if let draft {
                        TextEditor(text: draft.binding, selection: Bindable(draft).selection)
                            .frame(height: 0)
                            .onKeyPress(action: draft.inlineKey)
                            .focused(workspace.focus, equals: .editor)
                    }
                }
                .onChange(of: diff?.row) {
                    if let row = diff?.row { workspace.line = row }
                }
                .onChange(of: draft?.selection) {
                    if let row = diff?.row { workspace.reviewScroll.scrollTo(id: row) }
                }
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func location(_ entry: Entry) -> some View {
        let hunks = workspace.preview?.hunks ?? []
        let current = max(1, hunks.prefix { $0 <= (workspace.line ?? 0) }.count)
        return HStack {
            if hunks.count > 1 {
                Button(" ‹ ") { workspace.navigate { workspace.moveHunk(-1) } }
                Text("Hunk \(current)/\(hunks.count)")
                Button(" › ") { workspace.navigate { workspace.moveHunk(1) } }
            } else if let document = workspace.preview?.document {
                if entry.name.lowercased().hasSuffix(".md") { Text("Markdown  ") }
                Text("\(document.lineCount) lines")
            } else { Text(" ") }
            Spacer()
            if let index = workspace.project.changed.firstIndex(of: entry.id), width >= 35 {
                Button(" ‹ ") { workspace.navigate { workspace.nextFile(-1) } }
                Text("Change \(index + 1)/\(workspace.project.changed.count)")
                Button(" › ") { workspace.navigate { workspace.nextFile(1) } }
            }
        }
        .padding(.horizontal, 2).foregroundStyle(theme.muted, hovered: theme.accent)
        .lineLimit(1).frame(height: size.rows < 20 ? 1 : 3)
    }

    private func folder(_ entry: Entry) -> some View {
        let children = (workspace.project.children[entry.id] ?? []).compactMap { workspace.project.entries[$0] }
            .filter { !workspace.changesOnly || $0.changes > 0 }
        return VStack(alignment: .leading) {
            HStack {
                if entry.ignored && !workspace.isOpen(entry) {
                    Button("Open folder") { workspace.open(entry) }.foregroundStyle(theme.accent)
                } else {
                    Text(entry.ignored ? "\(children.count) items" : "\(entry.files) files").foregroundStyle(theme.muted)
                }
                Spacer()
                if entry.changes > 0 { theme.stats(entry.counts) }
            }.padding(.bottom, 1)
            List(children) { child in
                HStack {
                    Text(child.folder ? "▸ \(child.name.visible)" : "  \(child.name.visible)")
                        .foregroundStyle(child.ignored ? theme.muted : child.folder ? theme.folder : .default)
                    Spacer()
                    if child.changes > 0 { theme.stats(child.counts, zeros: false) }
                }
                .lineLimit(1).frame(height: 1)
                .onTapGesture {
                    workspace.select(child.id)
                    if child.folder {
                        if !workspace.isOpen(child) { workspace.open(child) }
                        workspace.focus.current = .files
                    } else { workspace.enter() }
                }
            }
        }
        .padding(.horizontal, 2)
    }
}
