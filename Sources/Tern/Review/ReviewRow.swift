import Starling

/// Keep the list and its scroll anchor mounted. Only the row with the caret
/// needs a text editor. Rows that moved but didn't change keep their views.
struct ReviewRow: View, @MainActor Equatable {
    let workspace: Workspace
    let review: ReviewLine
    let width: Int
    let editor: Draft?
    @Environment(\.size) private var size

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.workspace === rhs.workspace && lhs.review == rhs.review &&
        lhs.width == rhs.width && lhs.editor === rhs.editor
    }

    var body: some View {
        if let editor {
            HStack(alignment: .top) {
                Text("▌").bold().foregroundStyle(review.theme.accent)
                review.gutter.layoutPriority(1).onTapGesture { workspace.closeEditor() }
                TextEditor(text: editor.binding, selection: Bindable(editor).selection)
                    .lineStyle { line, number in
                        if number == 0 && line.utf8.elementsEqual(review.line.text.utf8) { return review.text }
                        let syntax = LineSyntax(editor.syntax, line: (review.line.new ?? 1) + number)
                        return (syntax?.styled(String(line), theme: review.theme) ?? Text(line)).foregroundStyle(review.ink)
                    }
                    .frame(maxWidth: .infinity, maxHeight: max(1, size.rows - 9), alignment: .leading)
                    // Invert just the selection, even over a Git addition.
                    .textSelectionColor(.default)
                    .onKeyPress { editor.rowKey($0, width: max(1, width - review.gutterColumns - 1)) }
                    .focused(workspace.focus, equals: .editor)
            }
            // TextEditor reserves its last column for the caret. That matches
            // the trailing padding in ReviewLine, so entering a row keeps its wrap.
            .background(review.fill)
        } else {
            review.gesture(DragGesture().onEnded { click in
                let column = click.location.column - (size.columns - width) - review.gutterColumns
                select(column: column, screenRow: click.location.row)
            })
            .contextMenu {
                if workspace.preview?.document?.editable == true, let number = review.line.new {
                    Button("Type at line \(number)") {
                        workspace.line = review.line.id
                        workspace.edit()
                    }.keyboardShortcut("e")
                    if workspace.showsDiff {
                        Button("Open in File") {
                            workspace.line = review.line.id
                            workspace.edit()
                            workspace.showDiff(false)
                        }.keyboardShortcut("E")
                    }
                }
                Button("Copy line") { workspace.copy(review.line.text) }.keyboardShortcut("y")
            }
        }
    }

    private func select(column: Int, screenRow: Int) {
        let row = review.line.id
        guard column >= 0, review.line.new != nil, workspace.preview?.document?.editable == true else {
            workspace.navigate {
                workspace.line = row
                workspace.focus.current = .review
            }
            return
        }
        let fragment = clickedFragment(at: screenRow)
        let prefix = review.line.text.distance(from: review.line.text.startIndex, to: fragment.startIndex)
        workspace.line = row
        workspace.edit()
        workspace.draft?.placeCursor(atColumn: min(column, ColumnWidth.of(fragment)), after: prefix)
    }

    /// The gesture gives a screen point. For a wrapped line, walk just the
    /// visible rows from the list's top anchor to find the piece under it.
    private func clickedFragment(at screenRow: Int) -> Substring {
        let columns = max(1, width - review.gutterColumns - 1)
        let pieces = review.line.text.wrapped(toWidth: columns)
        let scroll = workspace.reviewScroll
        guard pieces.count > 1, let first = scroll.id?.base as? Int, first <= review.line.id,
              let lines = workspace.draft?.buffer.rows ?? workspace.preview?.lines else { return pieces[0] }
        var y = (size.rows < 18 ? 2 : 5) - scroll.offset
        let diff = workspace.draft?.buffer
        for index in first..<review.line.id {
            let line = lines[index]
            if let number = line.new, diff?.hidden(number) == true { continue }
            let text = diff?.display(line).text ?? line.text
            y += line.kind == .header ? 1 : text.wrapped(toWidth: columns).count
        }
        return pieces[min(pieces.count - 1, max(0, screenRow - y))]
    }
}
