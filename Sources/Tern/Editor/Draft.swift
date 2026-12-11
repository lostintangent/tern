import Foundation
import Observation
import Starling

@MainActor @Observable
final class Draft {
    let document: Document
    private var buffer: String
    private(set) var inline: InlineDiff?
    var text: String { inline?.text ?? buffer }
    var value: String { inline?.value ?? buffer }
    var selection: TextSelection?
    var cursor: Int { selection?.range.lowerBound ?? 0 }
    var failure: String?
    var afterClosing: (() -> Void)?
    var dirty: Bool { inline?.dirty ?? !buffer.utf8.elementsEqual(document.text.utf8) }
    var line: Int {
        let start = inline.map { $0.displayedNumber($0.number) } ?? 1
        return start + value.prefix(cursor).count(where: { $0 == "\n" })
    }
    private typealias Snapshot = (String, TextSelection?, InlineDiff?)
    private var undo = [Snapshot]()
    private var redo = [Snapshot]()

    init(_ document: Document, line: Int, inline: InlineDiff? = nil) {
        self.document = document
        self.inline = inline
        buffer = document.text
        selection = TextSelection(insertionPoint: inline == nil ? document.offset(of: line) : 0)
    }

    var binding: Binding<String> {
        Binding(get: { self.value }, set: { self.replace($0) })
    }

    private func checkpoint() {
        undo.append((buffer, selection, inline))
        if undo.count > 100 { undo.removeFirst() }
        redo.removeAll()
    }

    private func replace(_ value: String) {
        checkpoint()
        if inline != nil { inline?.value = value } else { buffer = value }
    }

    func insert(_ value: String) {
        var next = self.value
        let start = next.index(next.startIndex, offsetBy: cursor)
        let end = next.index(start, offsetBy: selection?.range.count ?? 0)
        next.replaceSubrange(start..<end, with: value)
        replace(next)
        selection = TextSelection(insertionPoint: cursor + value.count)
    }

    func stepBack() {
        guard let state = undo.popLast() else { return }
        redo.append((buffer, selection, inline))
        (buffer, selection, inline) = state
    }

    func stepForward() {
        guard let state = redo.popLast() else { return }
        undo.append((buffer, selection, inline))
        (buffer, selection, inline) = state
    }

    func selectRow(_ id: Int, column: Int = 0) {
        guard let diff = inline, diff.rows.indices.contains(id), let n = diff.rows[id].new,
              !diff.joined.contains(n) else { return }
        inline?.row = id
        selection = TextSelection(insertionPoint: min(column, value.count))
    }

    func editWholeFile() {
        guard let diff = inline else { return }
        let base = diff.source.indices.prefix(diff.number - 1).reduce(0) { total, index in
            total + (diff.joined.contains(index + 1) ? 0 : diff.contents(index + 1).count + 1)
        }
        buffer = diff.text
        inline = nil
        if let range = selection?.range {
            selection = TextSelection(range: (base + range.lowerBound)..<(base + range.upperBound))
        }
    }

    func placeCursor(atColumn column: Int, after prefix: Int = 0) {
        var width = 0, offset = 0, remaining = prefix
        for character in value {
            if remaining > 0 {
                remaining -= character == "\t" ? 4 : 1
            } else {
                if character == "\n" { break }
                width += character == "\t" ? 4 : ColumnWidth.of(character)
                if width > column { break }
            }
            offset += 1
        }
        selection = TextSelection(insertionPoint: offset)
    }

    /// Let Starling handle typing, selection, and movement inside each editable row.
    func inlineKey(_ key: Key) -> KeyPress.Result {
        guard var diff = inline, selection?.isInsertion == true else { return .ignored }
        let before = value.prefix(cursor), after = value.dropFirst(cursor)
        switch key {
        case .up where !before.contains("\n"), .down where !after.contains("\n"):
            let step = key == .up ? -1 : 1
            guard let next = diff.neighbor(step), let number = diff.rows[next].new else { return .ignored }
            let target = diff.contents(number)
            let column = before.reversed().prefix(while: { $0 != "\n" }).count
            let first = step == 1 ? 0 : target.count - target.reversed().prefix(while: { $0 != "\n" }).count
            selectRow(next, column: first + min(column, target.dropFirst(first).prefix(while: { $0 != "\n" }).count))
        case .left where before.isEmpty, .right where after.isEmpty:
            let step = key == .left ? -1 : 1
            if let next = diff.neighbor(step) { selectRow(next, column: step < 0 ? .max : 0) }
        case Key(.backspace) where before.isEmpty, Key(.delete) where after.isEmpty:
            if let position = diff.join(key == Key(.backspace) ? -1 : 1) {
                checkpoint()
                inline = diff
                selection = TextSelection(insertionPoint: position)
            }
        default: return .ignored
        }
        return .handled
    }
}

extension Repository {
    func save(_ text: String, replacing document: Document) throws {
        let url = root.appendingPathComponent(document.path)
        let data = Data(text.replacing("\n", with: document.newline).utf8)
        guard document.editable, data.count <= 256 * 1024 else {
            throw ReviewError("Editing is limited to UTF-8 files up to 256 KiB")
        }
        let fm = FileManager.default
        let folder = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: url, create: true)
        defer { try? fm.removeItem(at: folder) }
        let temporary = folder.appendingPathComponent(url.lastPathComponent)
        try data.write(to: temporary)
        // Check after preparing the replacement, so a stale draft never deliberately replaces new work.
        guard let current = try? self.document(document.path), current.bytes == document.bytes else {
            throw ReviewError("File changed on disk. Your draft is safe. Copy it before closing.")
        }
        _ = try fm.replaceItemAt(url, withItemAt: temporary)
    }
}

extension Workspace {
    func edit() {
        beginEditing(inline: showsDiff)
    }

    func beginEditing(inline: Bool) {
        if let draft {
            if !inline { draft.editWholeFile() }
            else if let line { draft.selectRow(line) }
            focus.current = .editor
            return
        }
        guard let entry, !entry.folder else { return }
        guard let preview else { editWhenReady = inline; return }
        guard let document = preview.document, document.editable else {
            notice = "Read-only · edit UTF-8 text up to 256 KiB"
            return
        }
        var diff: InlineDiff?
        if inline, let line, preview.lines.indices.contains(line) {
            let selected = preview.lines[line]
            if selected.kind == .deletion || selected.kind == .note {
                notice = "Read-only · choose a working line or press E for the file"
                return
            }
            let start = selected.new == nil ? preview.lines[line...].first(where: { $0.new != nil })?.id : line
            if let start {
                diff = InlineDiff(preview.lines, document: document, row: start)
                guard diff != nil else {
                    notice = "Diff differs from the file · press E to open the file"
                    return
                }
            }
        }
        draft = Draft(document, line: currentLine ?? 1, inline: diff)
        focus.current = .editor
    }

    /// A click outside the text can navigate immediately unless it would lose edits.
    func navigate(_ action: @escaping () -> Void) {
        guard let draft else { action(); return }
        draft.afterClosing = action
        closeEditor()
    }

    func closeEditor() {
        if draft?.dirty == true {
            focus.current = .editor
            present(.discard)
        } else { leaveEditor() }
    }

    func leaveEditor() {
        let next = draft?.afterClosing
        draft = nil
        dialog = nil
        focus.current = .review
        if needsRefresh { refresh += 1 }
        next?()
    }

    func save() {
        guard let draft else { return }
        do {
            if draft.dirty { try repository.save(draft.text, replacing: draft.document) }
            targetLine = draft.line
            wantsDiff = true
            preview = nil
            notice = "Saved \(draft.document.path.visible)"
            refresh += 1
            leaveEditor()
        } catch {
            if dialog != nil { dismiss() }
            draft.failure = error.localizedDescription
        }
    }
}
