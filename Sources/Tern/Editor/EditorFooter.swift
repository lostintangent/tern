import Starling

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
                Hint("Esc", "Done", workspace.closeEditor)
                if size.columns >= 44 { Hint("⌃Z", "Undo", draft.stepBack) }
                if size.columns >= 56 { Hint("⌃Y", "Redo", draft.stepForward) }
                if size.columns >= 69, workspace.entry?.change != nil {
                    Hint("⌃O", workspace.showsDiff ? "File" : "Diff") { workspace.showDiff(!workspace.showsDiff) }
                }
                if size.columns >= 82 || draft.failure != nil {
                    Button("Copy draft") { workspace.copy(draft.text) }.foregroundStyle(theme.muted, hovered: theme.accent)
                }
                Spacer()
                if let notice = workspace.notice { Text(notice).foregroundStyle(theme.green) }
            }
            .lineLimit(1).padding(.horizontal, 2).frame(height: 1).background(theme.raised)
        }
    }
}
