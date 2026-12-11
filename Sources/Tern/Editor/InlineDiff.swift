/// A diff is a set of windows into the working file. Keep Git's rows stable while
/// typing and splice edits back by source line, never by the displayed patch text.
struct InlineDiff {
    let rows: [Line]
    let source: [Substring]
    var row: Int
    private(set) var edits = [Int: String]()
    private(set) var joined = Set<Int>()

    init?(_ lines: [Line], document: Document, row: Int) {
        guard lines.indices.contains(row), lines[row].new != nil else { return nil }
        let original = document.text.split(separator: "\n", omittingEmptySubsequences: false)
        // A Git filter can put different text or line numbers in the patch.
        for line in lines {
            guard let number = line.new else { continue }
            guard original.indices.contains(number - 1), String(original[number - 1]).visible == line.text else {
                return nil
            }
        }
        rows = lines
        source = original
        self.row = row
    }

    var number: Int { rows[row].new! }
    var dirty: Bool { !edits.isEmpty || !joined.isEmpty }
    var visibleRows: [Line] {
        joined.isEmpty ? rows : rows.filter { !joined.contains($0.new ?? 0) }
    }
    var value: String {
        get { contents(number) }
        set {
            if newValue.utf8.elementsEqual(source[number - 1].utf8) { edits.removeValue(forKey: number) }
            else { edits[number] = newValue }
        }
    }

    func contents(_ number: Int) -> String { edits[number] ?? String(source[number - 1]) }

    var text: String {
        source.indices.lazy.filter { !joined.contains($0 + 1) }.map { contents($0 + 1) }.joined(separator: "\n")
    }

    func displayedNumber(_ number: Int) -> Int {
        var offset = -joined.count(where: { $0 < number })
        for (index, value) in edits where index < number {
            offset += value.utf8.count(where: { $0 == 10 })
        }
        return number + offset
    }

    func display(_ line: Line) -> Line {
        guard let number = line.new else { return line }
        var result = line
        result.new = displayedNumber(number)
        if let value = edits[number] {
            result.text = value.split(separator: "\n", omittingEmptySubsequences: false)
                .map { String($0).visible }.joined(separator: "\n")
            result.emphasis = []
        }
        return result
    }

    func neighbor(_ step: Int) -> Int? {
        var next = row + step
        while rows.indices.contains(next) {
            if let n = rows[next].new, !joined.contains(n) { return next }
            next += step
        }
        return nil
    }

    /// Joining may cross a deleted line, but never the unseen text between two hunks.
    mutating func join(_ step: Int) -> Int? {
        guard let next = neighbor(step), let other = rows[next].new else { return nil }
        let first = min(number, other), last = max(number, other)
        guard ((first + 1)..<last).allSatisfy(joined.contains) else { return nil }
        let before = contents(first), after = contents(last)
        row = min(row, next)
        value = before + after
        edits.removeValue(forKey: last)
        joined.insert(last)
        return before.count
    }
}
