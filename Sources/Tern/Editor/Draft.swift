import Foundation
import Observation
import Starling

@MainActor @Observable
final class Draft {
    let document: Document
    var text: String
    var selection: TextSelection?
    var cursor: Int { selection?.range.lowerBound ?? 0 }
    var failure: String?
    var dirty: Bool { text != document.text }
    var line: Int { 1 + text.prefix(cursor).count(where: { $0 == "\n" }) }
    private var undo = [(String, TextSelection?)]()
    private var redo = [(String, TextSelection?)]()

    init(_ document: Document, line: Int) {
        self.document = document
        text = document.text
        selection = TextSelection(insertionPoint: document.offset(of: line))
    }

    var binding: Binding<String> {
        Binding(get: { self.text }, set: { self.replace($0) })
    }

    private func replace(_ value: String) {
        undo.append((text, selection))
        if undo.count > 100 { undo.removeFirst() }
        redo.removeAll()
        text = value
    }

    func insert(_ value: String) {
        var next = text
        let start = next.index(next.startIndex, offsetBy: cursor)
        let end = next.index(start, offsetBy: selection?.range.count ?? 0)
        next.replaceSubrange(start..<end, with: value)
        replace(next)
        selection = TextSelection(insertionPoint: cursor + value.count)
    }

    func stepBack() {
        guard let state = undo.popLast() else { return }
        redo.append((text, selection))
        (text, selection) = state
    }

    func stepForward() {
        guard let state = redo.popLast() else { return }
        undo.append((text, selection))
        (text, selection) = state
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
        guard let entry, !entry.folder else { return }
        guard let preview else { editWhenReady = true; return }
        guard let document = preview.document, document.editable else {
            notice = "Read-only · edit UTF-8 text up to 256 KiB"
            return
        }
        draft = Draft(document, line: currentLine ?? 1)
        focus.current = .editor
    }

    func closeEditor() {
        if draft?.dirty == true { present(.discard) }
        else { leaveEditor() }
    }

    func leaveEditor() {
        draft = nil
        dialog = nil
        focus.current = .review
        if needsRefresh { refresh += 1 }
    }

    func save() {
        guard let draft else { return }
        do {
            if draft.dirty { try repository.save(draft.text, replacing: draft.document) }
            targetLine = draft.line
            leaveEditor()
            wantsDiff = true
            preview = nil
            notice = "Saved \(draft.document.path.visible)"
            refresh += 1
        } catch {
            if dialog != nil { dismiss() }
            draft.failure = error.localizedDescription
        }
    }
}
