import Foundation
import Observation
import Starling
import StarlingSyntax

@MainActor @Observable
final class Draft {
    let document: Document
    let syntax: SyntaxDocument?
    private(set) var buffer: WorkingLines
    var text: String { buffer.text }
    var value: String { buffer.value }
    var selection: TextSelection? = TextSelection(insertionPoint: 0)
    var cursor: Int { selection?.range.lowerBound ?? 0 }
    var failure: String?
    var afterClosing: (() -> Void)?
    var dirty: Bool { buffer.dirty }
    var line: Int {
        buffer.displayedNumber(buffer.number) + value.prefix(cursor).utf8.count(where: { $0 == 10 })
    }
    private typealias Snapshot = (changes: WorkingLines.Changes, line: Int, selection: TextSelection?)
    private var snapshot: Snapshot { (buffer.changes, buffer.number, selection) }
    @ObservationIgnored private var selectingBackwards = false
    private var undo = [Snapshot]()
    private var redo = [Snapshot]()

    init?(_ document: Document, lines: [Line], row: Int) {
        guard let buffer = WorkingLines(lines, document: document, row: row) else { return nil }
        self.document = document
        syntax = SyntaxDocument(path: document.path, text: document.text)
        self.buffer = buffer
    }

    func show(_ lines: [Line], diff: Bool) -> Bool { buffer.show(lines, diff: diff) }

    var binding: Binding<String> {
        Binding(get: { self.value }, set: { self.replace($0) })
    }

    private func checkpoint() {
        undo.append(snapshot)
        if undo.count > 100 { undo.removeFirst() }
        redo.removeAll()
    }

    private func replace(_ value: String) {
        checkpoint()
        let previous = self.value
        buffer.value = value
        guard let syntax else { return }
        // Tokens come from the live row. Only rebuild the file's line states
        // if this edit moves a line break or changes how the next line starts.
        let index = buffer.displayedNumber(buffer.number) - 1
        if previous.contains("\n") || value.contains("\n")
            || syntax.language.tokens(in: value[...], after: syntax.state(before: index)).state
                != syntax.state(before: index + 1) {
            syntax.update(text)
        }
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
        redo.append(snapshot)
        buffer.restore(state.changes, at: state.line)
        syntax?.update(text)
        selection = state.selection
    }

    func stepForward() {
        guard let state = redo.popLast() else { return }
        undo.append(snapshot)
        buffer.restore(state.changes, at: state.line)
        syntax?.update(text)
        selection = state.selection
    }

    func selectRow(_ id: Int, column: Int = 0) {
        guard buffer.rows.indices.contains(id), let n = buffer.rows[id].new,
              !buffer.joined.contains(n) else { return }
        buffer.select(id)
        selection = TextSelection(insertionPoint: min(column, value.count))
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

    /// Leave Starling in charge inside a row. At its edges, transfer the
    /// caret to the next working line or grow the selection across the break.
    func rowKey(_ key: Key, width: Int = .max) -> KeyPress.Result {
        guard let range = selection?.range else { return .ignored }
        if range.isEmpty { selectingBackwards = false }
        if key == Key(.home, .control) || key == Key(.up, .super) {
            if let first = buffer.rows.first(where: { $0.new != nil }) { selectRow(first.id) }
            return .handled
        }
        if key == Key(.end, .control) || key == Key(.down, .super) {
            if let last = buffer.rows.last(where: { $0.new.map { !buffer.joined.contains($0) } ?? false }) {
                selectRow(last.id, column: .max)
            }
            return .handled
        }
        let extends = key.modifiers == .shift
        guard key.modifiers.isEmpty || extends else { return .ignored }
        let offset = selectingBackwards ? range.lowerBound : range.upperBound
        let step: Int
        let vertical: Bool
        switch key.code {
        case .backspace, .delete:
            guard range.isEmpty, !extends, offset == (key.code == .backspace ? 0 : value.count) else { return .ignored }
            var next = buffer
            if let position = next.join(key.code == .backspace ? -1 : 1) {
                checkpoint()
                buffer = next
                syntax?.update(text)
                selection = TextSelection(insertionPoint: position)
            }
            return .handled
        case .up, .down: step = key.code == .up ? -1 : 1; vertical = true
        case .left, .right: step = key.code == .left ? -1 : 1; vertical = false
        default: return .ignored
        }
        guard extends || range.isEmpty else { return .ignored }
        let text = value
        let column: Int
        if vertical {
            let pieces = text.wrapped(toWidth: width)
            let point = text.index(text.startIndex, offsetBy: offset)
            let index = pieces.lastIndex { $0.startIndex <= point } ?? 0
            column = ColumnWidth.of(text[pieces[index].startIndex..<point])
            if pieces.indices.contains(index + step) {
                guard extends else { return .ignored }
                let target = position(in: pieces[index + step], column: column)
                extendSelection(to: target, range: range)
                return .handled
            }
        } else {
            if (step < 0 && offset > 0) || (step > 0 && offset < text.count) {
                guard extends else { return .ignored }
                extendSelection(to: offset + step, range: range)
                return .handled
            }
            column = step < 0 ? .max : 0
        }
        guard let next = buffer.neighbor(step), let number = buffer.rows[next].new else { return .ignored }
        let target = buffer.contents(number)
        let pieces = target.wrapped(toWidth: width)
        let destination = vertical ? position(in: step < 0 ? pieces.last! : pieces[0], column: column)
            : (step < 0 ? target.count : 0)
        if extends {
            guard buffer.extend(to: next) else { return .handled }
            let shift = step < 0 ? target.count + 1 : 0
            let base = step > 0 ? text.count + 1 : 0
            extendSelection(to: base + destination, range: range, shift: shift)
        } else { selectRow(next, column: destination) }
        return .handled
    }

    private func extendSelection(to offset: Int, range: Range<Int>, shift: Int = 0) {
        let anchor = shift + (selectingBackwards ? range.upperBound : range.lowerBound)
        selectingBackwards = offset < anchor
        selection = TextSelection(range: min(offset, anchor)..<max(offset, anchor))
    }

    private func position(in piece: Substring, column: Int) -> Int {
        var offset = piece.base.distance(from: piece.base.startIndex, to: piece.startIndex)
        var remaining = column
        for character in piece {
            remaining -= ColumnWidth.of(character)
            if remaining < 0 { break }
            offset += 1
        }
        return offset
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
        if let draft {
            if let line { draft.selectRow(line) }
            focus.current = .editor
            return
        }
        guard let entry, !entry.folder else { return }
        guard let preview else { editWhenReady = true; return }
        guard let document = preview.document, document.editable else {
            notice = "Read-only · edit UTF-8 text up to 256 KiB"
            return
        }
        let lines = preview.lines
        let index = line ?? 0
        guard lines.indices.contains(index), lines[index].kind != .deletion, lines[index].kind != .note,
              let row = lines[index...].first(where: { $0.new != nil })?.id else {
            notice = "Read-only · choose a working line or open File"
            return
        }
        guard let draft = Draft(document, lines: lines, row: row) else {
            notice = "Diff differs from the file · open File to type"
            return
        }
        self.draft = draft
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
        if let draft, let lines = preview?.lines {
            // Discarding can remove temporary rows from the diff.
            line = lines.first { ($0.new ?? 0) >= draft.buffer.number }?.id ?? lines.last?.id
        }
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
            wantsDiff = showsDiff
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
