import Foundation

struct Counts: Equatable, Sendable {
    var added = 0
    var removed = 0
    var binary = false

    static func += (lhs: inout Self, rhs: Self) {
        lhs.added += rhs.added
        lhs.removed += rhs.removed
    }
}

struct Change: Equatable, Sendable {
    var kind: Kind
    var counts: Counts
    var from: String?

    enum Kind: String, Sendable {
        case added = "A", untracked = "?", modified = "M", deleted = "D", renamed = "R", conflict = "U"
        var title: String {
            switch self {
            case .added: "Added"
            case .untracked: "Untracked"
            case .modified: "Modified"
            case .deleted: "Deleted"
            case .renamed: "Renamed"
            case .conflict: "Conflict"
            }
        }
    }
}

struct Entry: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let parent: String
    let depth: Int
    let folder: Bool
    let change: Change?
    let ignored: Bool
    var changes = 0
    var files = 0
    var counts = Counts()
}

/// A directory index shared by both filters. Walking the visible tree never touches disk.
struct Project: Sendable {
    let branch: String?
    private(set) var entries = [String: Entry]()
    private(set) var children = [String: [String]]()
    private(set) var changed = [String]()
    private(set) var totals = Counts()
    private(set) var fileCount = 0

    init(branch: String? = nil, paths: Set<String> = [], changes: [String: Change] = [:],
         ignored: Set<String> = []) {
        self.branch = branch
        let regular = paths.union(changes.keys)
        for path in regular.union(ignored) {
            let countFile = !path.hasSuffix("/") && regular.contains(path)
            let parts = path.split(separator: "/")
            var parent = ""
            for (depth, part) in parts.enumerated() {
                let id = parent.isEmpty ? String(part) : parent + "/" + part
                let folder = depth < parts.count - 1 || path.hasSuffix("/")
                if entries[id] == nil {
                    children[parent, default: []].append(id)
                    entries[id] = Entry(id: id, name: String(part), parent: parent, depth: depth,
                                        folder: folder, change: changes[id],
                                        ignored: ignored.contains(folder ? id + "/" : id) && !regular.contains(id))
                }
                if countFile { entries[id]?.files += 1 }
                if let change = changes[path] {
                    entries[id]?.changes += 1
                    entries[id]?.counts += change.counts
                }
                parent = id
            }
            if countFile { fileCount += 1 }
            if let change = changes[path] { totals += change.counts }
        }
        for key in children.keys {
            children[key]?.sort { a, b in
                let a = entries[a]!, b = entries[b]!
                if a.folder != b.folder { return a.folder }
                return a.name.localizedStandardCompare(b.name) == .orderedAscending
            }
        }
        changed = rows(changesOnly: true, expanded: [], query: "", expandAll: true)
            .filter { !$0.folder }.map(\.id)
    }

    func rows(changesOnly: Bool, expanded: Set<String>, query: String, expandAll: Bool = false) -> [Entry] {
        var rows = [Entry]()
        func visit(_ parent: String) {
            for path in children[parent] ?? [] {
                guard let entry = entries[path], !changesOnly || entry.changes > 0 else { continue }
                let start = rows.count
                if !query.isEmpty && !entry.folder && !path.localizedCaseInsensitiveContains(query) { continue }
                rows.append(entry)
                if entry.folder && (expandAll || expanded.contains(path) || !query.isEmpty) {
                    visit(path)
                    if !query.isEmpty && rows.count == start + 1 && !path.localizedCaseInsensitiveContains(query) {
                        rows.removeLast()
                    }
                }
            }
        }
        visit("")
        return rows
    }

    func ancestors(of path: String) -> Set<String> {
        var result = Set<String>(), id = path
        while let parent = entries[id]?.parent, !parent.isEmpty {
            result.insert(parent)
            id = parent
        }
        return result
    }
}
