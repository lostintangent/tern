import Foundation
import Starling

extension Workspace {
    func isOpen(_ entry: Entry) -> Bool { !query.isEmpty || expanded.contains(entry.id) }

    func open(_ row: Entry) {
        focus.current = .files
        selected = row.id
        if row.folder {
            if !query.isEmpty { query = ""; selected = row.id }
            if !expanded.insert(row.id).inserted { expanded.remove(row.id) }
            else if row.ignored { refresh += 1 }
            expanded.formUnion(project.ancestors(of: row.id))
            rebuild()
        }
    }

    func enter() {
        guard let entry else { return }
        if entry.folder { open(entry) } else { focus.current = .review }
    }

    func horizontal(_ forward: Bool) {
        guard let entry else { return }
        if forward {
            if !entry.folder { enter() }
            else if !isOpen(entry) { open(entry) }
            else if let child = rows.first(where: { $0.parent == entry.id }) { selected = child.id }
        } else if entry.folder && isOpen(entry) { open(entry) }
        else if !entry.parent.isEmpty { selected = entry.parent }
    }

    func toggleIgnored() {
        guard project.branch != nil else { return }
        if changesOnly { filter(false); showsIgnored = true }
        else { showsIgnored.toggle() }
        focus.current = .files
        refresh += 1
    }

    func filter(_ changes: Bool) {
        guard project.branch != nil else { return }
        changesOnly = changes
        if changes { expandChanges() }
        focus.current = .files
        rebuild(pickFile: true)
    }

    private func expandChanges() {
        expanded.formUnion(project.entries.values.lazy.filter { $0.folder && $0.changes > 0 }.map(\.id))
    }

    func finishSearch(clear: Bool) {
        if let selected { expanded.formUnion(project.ancestors(of: selected)) }
        if clear { query = "" }
        focus.current = .files
    }

    func nextFile(_ step: Int) {
        let files = project.changed.filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) }
        guard !files.isEmpty else { notice = "No matching changes"; return }
        let index = selected.flatMap { files.firstIndex(of: $0) } ?? (step > 0 ? -1 : 0)
        select(files[(index + files.count + step) % files.count])
    }

    func select(_ id: String) {
        expanded.formUnion(project.ancestors(of: id))
        selected = id
        rebuild()
    }
}
