import Starling

struct Tern: App {
    let workspace: Workspace
    var body: some View { Window(workspace: workspace) }
}

struct Window: View {
    let workspace: Workspace
    @Environment(\.theme) private var theme
    @Environment(\.isFocused) private var focused
    @Environment(\.quit) private var quit
    @Environment(\.clock) private var clock
    @Environment(\.size) private var size

    var body: some View {
        ZStack {
            content.dimmed(workspace.dialog != nil, onTap: workspace.dismiss)
            if workspace.dialog != nil { Dialog(workspace: workspace) }
        }
        .tint(theme.accent)
        .textSelectionColor(theme.selection)
        .menuColors(fill: theme.raised, selection: theme.selection, rule: theme.rule, destructive: theme.red)
        .hoverHighlight(0.055)
        .terminalTitle("\(workspace.repository.root.lastPathComponent.visible) · Tern")
        .onKeyPress { workspace.press($0, quit: quit) }
        .task(id: workspace.showsIgnored) { await workspace.watch() }
        .task(id: workspace.refresh) { await workspace.scan() }
        .task(id: workspace.request) { await workspace.load() }
        .task(id: workspace.notice) {
            guard workspace.notice != nil else { return }
            do { try await clock.sleep(for: .seconds(2)) } catch { return }
            workspace.notice = nil
        }
        .onChange(of: focused) { if focused && workspace.draft == nil { workspace.refresh += 1 } }
        .onChange(of: workspace.focus.current) {
            if workspace.focus.current != .find { workspace.find = nil }
            if let pane = workspace.focus.current, pane == .files || pane == .search {
                workspace.navigate {
                    workspace.fullScreen = false
                    workspace.focus.current = pane
                }
            }
        }
    }

    @ViewBuilder private var content: some View {
        if let draft = workspace.draft, draft.inline == nil {
            Editor(workspace: workspace, draft: draft)
        } else {
            VStack {
                panes
                if let draft = workspace.draft {
                    EditorFooter(workspace: workspace, draft: draft)
                } else { Shortcuts(workspace: workspace) }
            }
        }
    }

    @ViewBuilder private var panes: some View {
        let width = size.columns
        let pane = workspace.dialog == nil ? workspace.focus.current : workspace.previousPane
        if width < 75 || workspace.fullScreen {
            if pane == .review || pane == .find || pane == .editor { ReviewPane(workspace: workspace, width: width) }
            else { FileTree(workspace: workspace, width: width) }
        } else {
            let tree = workspace.treeColumns(in: width)
            HStack(alignment: .top) {
                FileTree(workspace: workspace, width: tree)
                Divider().foregroundStyle(theme.rule, hovered: theme.accent)
                    .gesture(DragGesture().onChanged { workspace.treeWidth = max(24, min(width - 42, $0.location.column)) })
                    .pointerStyle(.columnResize)
                ReviewPane(workspace: workspace, width: width - tree - 1)
            }
        }
    }
}
