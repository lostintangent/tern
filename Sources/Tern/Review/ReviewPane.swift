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
                Button("‹ Files") { workspace.focus.current = .files }.foregroundStyle(theme.accent)
            }
            let parent = entry.parent.isEmpty ? "" : entry.parent.visible.replacing("/", with: " / ") + " / "
            (Text(parent).foregroundStyle(theme.muted) + Text(entry.name.visible).bold())
                .truncationMode(.head)
                .onTapGesture { workspace.copy(entry.id) }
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
                theme.tab("File", selected: !workspace.showsDiff) { workspace.showDiff(false) }
            }
            Spacer()
            if let change = entry.change, width >= 42 {
                let status = change.from.map { "Renamed from \($0.visible)" } ?? change.kind.title
                Text(status).foregroundStyle(theme.status(change.kind)).truncationMode(.middle)
                    .padding(.trailing, 2)
            }
            if workspace.preview?.document?.editable == true {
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
                let numbers = String(max(preview.lines.last?.new ?? 0, preview.lines.last?.old ?? 0)).count
                let double = workspace.showsDiff && width >= 55
                let digits = max(3, numbers)
                List(preview.lines, selection: Bindable(workspace).line) { line in
                    let review = ReviewLine(line: line, theme: theme, double: double, digits: digits,
                               active: (workspace.focus.current == .review || workspace.find != nil) && line.id == workspace.line,
                               needle: workspace.find?.text ?? "",
                               markdown: entry.name.lowercased().hasSuffix(".md"))
                    review.gesture(DragGesture().onEnded { click in
                            workspace.line = line.id
                            if let last = workspace.lastClick, last.path == entry.id, last.row == line.id,
                               last.time.duration(to: .now) < .milliseconds(450), line.new != nil {
                                workspace.lastClick = nil
                                workspace.edit()
                                if let draft = workspace.draft, draft.inline != nil {
                                    draft.placeCursor(atColumn: click.location.column - (size.columns - width) - review.gutterColumns)
                                }
                            } else { workspace.lastClick = (entry.id, line.id, .now) }
                        })
                        .contextMenu {
                            if preview.document?.editable == true, let number = line.new {
                                Button("Edit at line \(number)") {
                                    workspace.line = line.id
                                    workspace.edit()
                                }.keyboardShortcut("e")
                                if workspace.showsDiff {
                                    Button("Edit whole file") {
                                        workspace.line = line.id
                                        workspace.beginEditing(inline: false)
                                    }.keyboardShortcut("E")
                                }
                            }
                            Button("Copy line") { workspace.copy(line.text) }.keyboardShortcut("y")
                        }
                }
                .scrollPosition(workspace.reviewScroll)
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
                Button(" ‹ ") { workspace.moveHunk(-1) }
                Text("Hunk \(current)/\(hunks.count)")
                Button(" › ") { workspace.moveHunk(1) }
            } else if let document = workspace.preview?.document {
                if entry.name.lowercased().hasSuffix(".md") { Text("Markdown  ") }
                Text("\(document.lineCount) lines")
            } else { Text(" ") }
            Spacer()
            if let index = workspace.project.changed.firstIndex(of: entry.id), width >= 35 {
                Button(" ‹ ") { workspace.nextFile(-1) }
                Text("Change \(index + 1)/\(workspace.project.changed.count)")
                Button(" › ") { workspace.nextFile(1) }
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

struct ReviewLine: View {
    let line: Line
    let theme: Theme
    let double: Bool
    let digits: Int
    let active: Bool
    let needle: String
    let markdown: Bool

    private var ink: Color {
        switch line.kind {
        case .addition: theme.green
        case .deletion: theme.red
        case .header: theme.folder
        case .note: theme.muted
        case .context: .default
        }
    }

    private var fill: Color {
        switch line.kind {
        case .addition: theme.addition
        case .deletion: theme.deletion
        case .header: theme.panel
        default: active ? theme.raised : .default
        }
    }

    var body: some View {
        HStack(alignment: .top) {
            Text(active ? "▌" : " ").foregroundStyle(theme.accent).bold().layoutPriority(2)
            if line.kind == .header {
                Text(" \(line.text)").foregroundStyle(ink).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                gutter.layoutPriority(1)
                text.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.trailing, 1).background(fill)
    }

    var gutterColumns: Int { 3 + (digits + 1) * (double ? 2 : 1) }

    var gutter: some View {
        let sign = line.kind == .addition ? "+" : line.kind == .deletion ? "−" : " "
        return HStack(spacing: 1) {
            if double { number(line.old) }
            number(line.new ?? (double ? nil : line.old))
            Text("\(sign) ").bold().foregroundStyle(ink)
        }.lineLimit(1)
    }

    private func number(_ n: Int?) -> some View {
        Text(n.map(String.init) ?? " ").foregroundStyle(active ? theme.accent : theme.muted)
            .frame(width: digits, alignment: .trailing)
    }

    private var text: Text {
        let value = line.text
        if !needle.isEmpty, let range = value.range(of: needle, options: .caseInsensitive) {
            let mark = Text(value[range]).bold().inverse()
            return (Text(value[..<range.lowerBound]) + mark + Text(value[range.upperBound...])).foregroundStyle(ink)
        }
        if !line.emphasis.isEmpty {
            let fill = line.kind == .addition ? theme.inserted : theme.removed
            var text = Text(""), start = value.startIndex
            for range in line.emphasis {
                text += Text(value[start..<range.lowerBound])
                text += Text(value[range]).background(fill).bold()
                start = range.upperBound
            }
            text += Text(value[start...])
            return text.foregroundStyle(ink)
        }
        if markdown && line.kind == .context && value.hasPrefix("#") {
            return Text(value).bold().foregroundStyle(theme.folder)
        }
        return Text(value.isEmpty ? " " : value).foregroundStyle(ink)
    }
}
