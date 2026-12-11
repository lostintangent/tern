import Foundation
import StarlingSyntax

struct Line: Identifiable, Equatable, Sendable {
    enum Kind { case header, context, addition, deletion, note }
    var id: Int
    let kind: Kind
    var old: Int?
    var new: Int?
    var text: String
    var emphasis = [Range<String.Index>]()

    static func source(_ text: String, added: Bool = false) -> [Line] {
        if text.isEmpty { return [Line(id: 0, kind: .context, new: 1, text: "")] }
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        if added && text.last == "\n" { lines.removeLast() }
        return lines.enumerated().map {
            Line(id: $0, kind: added ? .addition : .context, new: $0 + 1, text: String($1).visible)
        }
    }

    static func diff(_ patch: String) -> [Line] {
        var lines = [Line]()
        var old = 0, new = 0, deletions = [Int](), pair = 0
        for row in patch.replacing("\r\n", with: "\n").split(separator: "\n") {
            if row.hasPrefix("@@ ") {
                let fields = row.split(separator: " ")
                guard fields.count >= 4,
                      let a = Int(fields[1].dropFirst().prefix(while: \.isNumber)),
                      let b = Int(fields[2].dropFirst().prefix(while: \.isNumber)) else { continue }
                old = a
                new = b
                lines.append(Line(id: lines.count, kind: .header, text: String(row).visible))
                deletions = []
                pair = 0
                continue
            }
            guard !lines.isEmpty else { continue }
            let text = String(row.dropFirst()).visible
            switch row.first {
            case " ":
                lines.append(Line(id: lines.count, kind: .context, old: old, new: new, text: text))
                old += 1
                new += 1
                deletions = []
                pair = 0
            case "-":
                deletions.append(lines.count)
                lines.append(Line(id: lines.count, kind: .deletion, old: old, text: text))
                old += 1
            case "+":
                var line = Line(id: lines.count, kind: .addition, new: new, text: text)
                if pair < deletions.count {
                    highlight(&lines[deletions[pair]], &line)
                    pair += 1
                }
                lines.append(line)
                new += 1
            case "\\":
                lines.append(Line(id: lines.count, kind: .note, text: text))
            default: continue
            }
        }
        return lines
    }

    /// Compare words within each replacement. Cap the work on minified and generated files.
    private static func highlight(_ before: inout Line, _ after: inout Line) {
        guard before.text.utf8.count <= 2048, after.text.utf8.count <= 2048 else { return }
        let old = words(in: before.text), new = words(in: after.text)
        guard old.count + new.count <= 256 else { return }
        let delta = new.difference(from: old)
        let removed = delta.removals.map(\.offset), inserted = delta.insertions.map(\.offset)
        // If the lines share only whitespace or punctuation, their row colors tell the story.
        let common = old.indices.filter { !removed.contains($0) && old[$0].first?.isLetter == true }
        let kept = common.reduce(0) { $0 + old[$1].count }
        guard kept >= min(before.text.count, after.text.count) / 5, kept > 0 else { return }
        before.emphasis = spans(removed, in: old)
        after.emphasis = spans(inserted, in: new)
    }

    private static func words(in text: String) -> [Substring] {
        var result = [Substring]()
        var start = text.startIndex
        while start < text.endIndex {
            var end = text.index(after: start)
            if text[start].isLetter || text[start].isNumber {
                while end < text.endIndex && (text[end].isLetter || text[end].isNumber) {
                    text.formIndex(after: &end)
                }
            }
            result.append(text[start..<end])
            start = end
        }
        return result
    }

    private static func spans(_ offsets: [Int], in words: [Substring]) -> [Range<String.Index>] {
        var ranges = [Range<String.Index>]()
        var previous: Int?
        for index in offsets where words[index].first?.isWhitespace == false {
            let word = words[index]
            if let previous, let last = ranges.last,
               words[(previous + 1)..<index].allSatisfy({ $0.first?.isWhitespace == true }) {
                ranges[ranges.count - 1] = last.lowerBound..<word.endIndex
            } else { ranges.append(word.startIndex..<word.endIndex) }
            previous = index
        }
        return ranges
    }
}

private extension CollectionDifference.Change {
    var offset: Int {
        switch self {
        case .remove(let offset, _, _), .insert(let offset, _, _): offset
        }
    }
}

struct Preview: Sendable {
    var document: Document?
    var lines = [Line]() {
        didSet { hunks = lines.compactMap { $0.kind == .header ? $0.id : nil } }
    }
    var message: String?
    var deletedStates = [Int: LineState]()
    private(set) var hunks = [Int]()
    private var otherTab: [Line]?
    private var showingFile = false

    init(document: Document? = nil, lines: [Line] = []) {
        self.document = document
        self.lines = lines
        hunks = lines.compactMap { $0.kind == .header ? $0.id : nil }
    }

    // Keep the exact same disk snapshot and Git comparison for both tabs.
    mutating func showDiff(_ diff: Bool) {
        guard let document, diff == showingFile else { return }
        let next = otherTab ?? Line.source(document.text)
        otherTab = lines
        lines = next
        showingFile.toggle()
    }
}

extension Repository {
    func preview(_ entry: Entry) -> Preview {
        var preview = Preview()
        do {
            let change = entry.change
            if change?.kind != .deleted { preview.document = try document(entry.id) }
            if change == nil {
                if let document = preview.document { preview.lines = Line.source(document.text) }
                preview.message = "Empty file"
            } else if change?.kind == .added || change?.kind == .untracked {
                preview.lines = Line.source(preview.document?.text ?? "", added: true)
                preview.message = "Empty file"
            } else if change?.counts.binary == true {
                preview.message = "Binary file changed"
            } else {
                let paths = [change?.from, entry.id].compactMap { $0 }
                let patch = try git(["diff", "--relative", "--no-color", "--no-textconv", "--no-ext-diff",
                                     "--find-renames", "--unified=4", "HEAD", "--"] + paths, limit: 3 * 1024 * 1024)
                preview.lines = Line.diff(patch.utf8String)
                preview.indexDeletions(in: entry.id)
                preview.message = change?.from.map { "Renamed from \($0.visible)" } ?? "No line changes"
            }
        } catch { preview.message = error.localizedDescription }
        return preview
    }
}
