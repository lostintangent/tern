import Foundation
import Observation
import Starling

/// Find in what’s on screen, so a search can also reach text that was deleted.
@MainActor @Observable
final class Find {
    var text = ""
    private(set) var matches = [Int]()

    func update(_ workspace: Workspace) {
        guard !text.isEmpty, let lines = workspace.preview?.lines else { matches = []; return }
        matches = lines.compactMap { line in
            line.kind != .header && line.text.localizedCaseInsensitiveContains(text) ? line.id : nil
        }
        if let first = matches.first, !matches.contains(workspace.line ?? -1) { workspace.line = first }
    }

    func move(_ step: Int, in workspace: Workspace) {
        guard !matches.isEmpty else { return }
        let current = matches.firstIndex(of: workspace.line ?? -1) ?? (step > 0 ? -1 : 0)
        workspace.line = matches[(current + step + matches.count) % matches.count]
    }
}

struct FindBar: View {
    let workspace: Workspace
    let find: Find
    @Environment(\.theme) private var theme

    var body: some View {
        let index = find.matches.firstIndex(of: workspace.line ?? -1)
        HStack(spacing: 1) {
            Text("Find").bold().foregroundStyle(theme.accent)
            TextField(workspace.showsDiff ? "In diff" : "In file", text: Bindable(find).text)
                .focused(workspace.focus, equals: .find)
                .onChange(of: find.text) { find.update(workspace) }
            Text("\(index.map { $0 + 1 } ?? 0)/\(find.matches.count)").foregroundStyle(theme.muted)
            Button(" ↑ ") { find.move(-1, in: workspace) }
            Button(" ↓ ") { find.move(1, in: workspace) }
            Button(" × ") { workspace.endFind() }
        }
        .padding(.horizontal, 2).frame(height: 1).lineLimit(1)
    }
}

extension Workspace {
    func startFind() {
        guard let entry, !entry.folder else { return }
        find = Find()
        focus.current = .find
    }

    func endFind() {
        find = nil
        focus.current = .review
    }
}
