/// A diff is a set of windows into the working file. Keep Git's rows stable while
/// typing and splice edits back by source line, never by the displayed patch text.
struct WorkingLines {
    private(set) var rows: [Line]
    let source: [Substring]
    private(set) var row: Int
    private var patch: [Line]?
    struct Changes {
        var edits = [Int: String]()
        var joined = Set<Int>()
        // A selection can span adjacent rows without changing the document.
        var through: Int?
    }
    private(set) var changes = Changes()
    var joined: Set<Int> { changes.joined }

    init?(_ lines: [Line], document: Document, row: Int) {
        guard lines.indices.contains(row), lines[row].new != nil else { return nil }
        source = document.text.split(separator: "\n", omittingEmptySubsequences: false)
        rows = lines
        self.row = row
        guard matches(lines) else { return nil }
    }

    private func matches(_ lines: [Line]) -> Bool {
        // A Git filter can put different text or line numbers in the patch.
        var previous = 0
        for line in lines {
            guard let number = line.new else { continue }
            guard number > previous, source.indices.contains(number - 1), String(source[number - 1]).visible == line.text else {
                return false
            }
            previous = number
        }
        return true
    }

    // Undo restores source coordinates, never a row index from the other tab.
    mutating func restore(_ state: Changes, at number: Int) {
        changes = state
        if let patch { rows = includingEdits(in: patch, at: number) }
        row = rows.firstIndex { $0.new == number }!
    }

    mutating func show(_ lines: [Line], diff: Bool) -> Bool {
        guard !diff || matches(lines) else { return false }
        let anchor = number
        rows = lines
        patch = diff ? lines : nil
        restore(changes, at: anchor)
        return true
    }

    /// When a File edit falls between Git hunks, show that working line in
    /// Diff too. Keep these rows distinct from Git's counts until the save.
    private func includingEdits(in lines: [Line], at anchor: Int) -> [Line] {
        var needed = Set(changes.edits.keys)
        needed.insert(anchor)
        for n in joined where !joined.contains(n - 1) { needed.insert(n - 1) }
        for line in lines {
            if let n = line.new { needed.remove(n) }
        }
        guard !needed.isEmpty else { return lines }
        var extra = needed.sorted()[...], result = [Line]()
        func insert(before limit: Int) {
            while let n = extra.first, n < limit {
                extra.removeFirst()
                let title = changes.edits[n] != nil || joined.contains(n + 1) ? "Unsaved" : "File"
                result.append(Line(id: result.count, kind: .header, text: "\(title) · Line \(displayedNumber(n))"))
                result.append(Line(id: result.count, kind: .context, new: n, text: String(source[n - 1]).visible))
            }
        }
        for var line in lines {
            if line.kind == .header, let first = lines[line.id...].lazy.compactMap(\.new).first { insert(before: first) }
            line.id = result.count
            result.append(line)
        }
        insert(before: .max)
        return result
    }

    var number: Int { rows[row].new! }
    var dirty: Bool { !changes.edits.isEmpty || !joined.isEmpty }
    var visibleRows: [Line] {
        joined.isEmpty && changes.through == nil ? rows : rows.filter { !hidden($0.new ?? 0) }
    }

    func hidden(_ n: Int) -> Bool {
        joined.contains(n) || (n > number && n <= (changes.through ?? number))
    }

    mutating func select(_ id: Int) {
        row = id
        changes.through = nil
    }

    var value: String {
        get {
            guard let last = changes.through else { return contents(number) }
            return (number...last).filter { !joined.contains($0) }.map(contents).joined(separator: "\n")
        }
        set {
            if let last = changes.through {
                for n in (number + 1)...last {
                    changes.edits.removeValue(forKey: n)
                    changes.joined.insert(n)
                }
                changes.through = nil
            }
            if newValue.utf8.elementsEqual(source[number - 1].utf8) { changes.edits.removeValue(forKey: number) }
            else { changes.edits[number] = newValue }
        }
    }

    func contents(_ number: Int) -> String { changes.edits[number] ?? String(source[number - 1]) }

    var text: String {
        source.indices.lazy.filter { !joined.contains($0 + 1) }.map { contents($0 + 1) }.joined(separator: "\n")
    }

    func displayedNumber(_ number: Int) -> Int {
        var offset = -joined.count(where: { $0 < number })
        for (index, value) in changes.edits where index < number {
            offset += value.utf8.count(where: { $0 == 10 })
        }
        return number + offset
    }

    func display(_ line: Line) -> Line {
        guard let number = line.new else { return line }
        var result = line
        result.new = displayedNumber(number)
        if let value = changes.edits[number] {
            result.text = value.split(separator: "\n", omittingEmptySubsequences: false)
                .map { String($0).visible }.joined(separator: "\n")
            result.emphasis = []
        }
        return result
    }

    func neighbor(_ step: Int) -> Int? {
        var next = row + step
        while rows.indices.contains(next) {
            if let n = rows[next].new, !hidden(n) { return next }
            next += step
        }
        return nil
    }

    /// Extend the editor only over adjacent working lines. A diff gap may
    /// contain a page of unseen text, which a selection must never replace.
    mutating func extend(to next: Int) -> Bool {
        guard let other = rows[next].new else { return false }
        let last = changes.through ?? number
        let gap = other < number ? (other + 1)..<number : (last + 1)..<other
        guard gap.allSatisfy(joined.contains) else { return false }
        changes.through = max(last, other)
        row = min(next, row)
        return true
    }

    mutating func join(_ step: Int) -> Int? {
        guard let next = neighbor(step), let other = rows[next].new else { return nil }
        let before = step < 0 ? contents(other) : value
        let after = step < 0 ? value : contents(other)
        guard extend(to: next) else { return nil }
        value = before + after
        return before.count
    }
}
