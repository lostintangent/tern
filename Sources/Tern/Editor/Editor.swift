import Starling

struct Editor: View {
    let workspace: Workspace
    let draft: Draft
    @Environment(\.theme) private var theme
    @Environment(\.size) private var size

    var body: some View {
        VStack(alignment: .leading) {
            heading
            TextEditor(text: draft.binding, selection: Bindable(draft).selection)
                .padding(.horizontal, max(2, (size.columns - 100) / 2))
                .padding(.vertical, size.rows >= 15 ? 1 : 0)
                .focused(workspace.focus, equals: .editor)
            EditorFooter(workspace: workspace, draft: draft)
        }
    }

    private var heading: some View {
        HStack(spacing: 1) {
            Text(" EDIT ").bold()
                .foregroundStyle(theme.accent).background(theme.selection)
            Text(draft.document.path.visible).bold().truncationMode(.head)
            if draft.dirty { Text("●").foregroundStyle(theme.gold) }
            Spacer()
            Text("Ln \(draft.line)").foregroundStyle(theme.muted).layoutPriority(1)
        }
        .padding(.horizontal, 2).frame(height: size.rows >= 18 ? 3 : 1).lineLimit(1)
        .background(theme.panel)
    }
}

struct EditorFooter: View {
    let workspace: Workspace
    let draft: Draft
    @Environment(\.theme) private var theme
    @Environment(\.size) private var size

    var body: some View {
        VStack(alignment: .leading) {
            if let failure = draft.failure {
                Text(failure).foregroundStyle(theme.red).padding(.horizontal, 2)
            }
            HStack(spacing: 2) {
                Hint("⌃S", "Save", workspace.save)
                Hint("Esc", draft.inline == nil ? "Close" : "Review", workspace.closeEditor)
                if size.columns >= 44 { Hint("⌃Z", "Undo", draft.stepBack) }
                if size.columns >= 56 { Hint("⌃Y", "Redo", draft.stepForward) }
                if size.columns >= 77, draft.inline != nil { Hint("⌃O", "Whole file", draft.editWholeFile) }
                if size.columns >= (draft.inline == nil ? 72 : 89) || draft.failure != nil {
                    Button("Copy draft") { workspace.copy(draft.text) }.foregroundStyle(theme.muted, hovered: theme.accent)
                }
                Spacer()
                if let notice = workspace.notice { Text(notice).foregroundStyle(theme.green) }
            }
            .lineLimit(1).padding(.horizontal, 2).frame(height: 1).background(theme.raised)
        }
    }
}
