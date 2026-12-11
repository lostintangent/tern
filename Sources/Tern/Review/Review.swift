import Starling

extension Workspace {
    func showDiff(_ diff: Bool) {
        guard entry?.change != nil, showsDiff != diff else { return }
        let anchor = currentLine
        wantsDiff = diff
        resetPreview()
        targetLine = anchor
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
        let diff: Bool
    }
    var request: Request { Request(generation: generation, id: selected, diff: showsDiff) }

    func load() async {
        guard let entry, !entry.folder else { return }
        let key = request
        guard let result = try? await background({ [repository] in repository.preview(entry, diff: key.diff) }) else { return }
        guard !Task.isCancelled, request == key else { return }
        guard draft == nil else { needsRefresh = true; return }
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
        if let inline = editWhenReady { editWhenReady = nil; beginEditing(inline: inline) }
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
