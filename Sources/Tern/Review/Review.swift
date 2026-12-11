import Starling

extension Workspace {
    func showDiff(_ diff: Bool) {
        guard let change = entry?.change, change.kind != .deleted, showsDiff != diff else { return }
        let anchor = currentLine
        guard var view = preview else { wantsDiff = diff; return }
        view.showDiff(diff)
        if let draft {
            guard draft.show(view.lines, diff: diff) else {
                notice = "Diff differs from the file · save or finish typing first"
                return
            }
            line = draft.buffer.row
        } else {
            line = view.lines.first { ($0.new ?? 0) >= (anchor ?? 1) }?.id
                ?? view.lines.last(where: { $0.new != nil })?.id ?? view.lines.first?.id
        }
        wantsDiff = diff
        preview = view
        if let line { reviewScroll.scrollTo(id: line) }
    }

    func resetPreview() {
        find = nil
        preview = nil
        line = nil
        targetLine = nil
        reviewScroll = ScrollPosition()
    }

    struct Request: Equatable {
        let generation: Int
        let id: String?
    }
    var request: Request { Request(generation: generation, id: selected) }

    func load() async {
        guard let entry, !entry.folder else { return }
        let key = request
        guard var result = try? await background({ [repository] in repository.preview(entry) }) else { return }
        guard !Task.isCancelled, request == key else { return }
        guard draft == nil else { needsRefresh = true; return }
        if entry.change != nil && !showsDiff { result.showDiff(false) }
        let target = targetLine ?? currentLine
        preview = result
        if let target, let match = result.lines.first(where: { ($0.new ?? 0) >= target }) {
            line = match.id
            if targetLine != nil { reviewScroll.scrollTo(id: match.id) }
        } else if line == nil || !result.lines.indices.contains(line ?? -1) {
            line = result.lines.first(where: { $0.kind == .addition })?.id ?? result.lines.first?.id
        }
        targetLine = nil
        find?.update(self)
        if editWhenReady { editWhenReady = false; edit() }
    }

    func moveHunk(_ step: Int) {
        guard let hunks = preview?.hunks, !hunks.isEmpty else { return }
        let at = line ?? 0
        let current = hunks.lastIndex { $0 <= at } ?? 0
        let index = (current + step + hunks.count) % hunks.count
        let start = hunks[index]
        let end = index + 1 < hunks.count ? hunks[index + 1] : (preview?.lines.count ?? start)
        line = preview?.lines[start..<end].first(where: { $0.kind == .addition || $0.kind == .deletion })?.id ?? start
        focus.current = .review
    }
}
