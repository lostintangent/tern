import Foundation
import Testing
@testable import Tern

func inFolder(_ body: (Repository) throws -> Void) throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).resolvingSymlinksInPath()
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    try body(Repository(root: root))
}

extension Repository {
    func write(_ name: String, _ text: String) throws {
        let url = root.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    func commit() throws {
        _ = try git(["add", "."])
        _ = try git(["-c", "user.name=Test", "-c", "user.email=test@example.org", "-c", "commit.gpgsign=false",
                     "-c", "core.hooksPath=/dev/null", "commit", "-m", "base"])
    }
}

@Test func combinedChanges() throws {
    try inFolder { repo in
        _ = try repo.git(["init", "-b", "main"])
        try repo.write("one.md", "rename\n")
        try repo.write("docs/page 1.md", "before\nsame\n")
        try repo.write("gone", "old\n")
        try repo.write(".gitignore", "ignored\n")
        try repo.commit()
        _ = try repo.git(["mv", "one.md", "two.md"])
        try repo.write("docs/page 1.md", "after\nsame\n")
        _ = try repo.git(["add", "."])
        try repo.write("docs/page 1.md", "after\nsame\nlast\n")
        try repo.write("docs/a\tb", "first\nsecond")
        try repo.write("image", "a\0b")
        try repo.write("ignored", "omit")
        try FileManager.default.removeItem(at: repo.root.appendingPathComponent("gone"))
        let project = try repo.scan()
        #expect(project.branch == "main")
        #expect(project.changed.count == 5)
        #expect(project.totals == Counts(added: 4, removed: 2))
        #expect(project.entries["ignored"] == nil)
        #expect(project.entries["docs"]?.counts == Counts(added: 4, removed: 1))
        #expect(project.entries["two.md"]?.change?.from == "one.md")
        #expect(project.entries["docs/a\tb"]?.change?.counts.added == 2)
        #expect(project.entries["image"]?.change?.counts.binary == true)
        let page = try #require(project.entries["docs/page 1.md"])
        let diff = repo.preview(page, diff: true)
        #expect(diff.lines.map(\.kind) == [.header, .deletion, .addition, .context, .addition])
        #expect(diff.lines.last?.new == 3)
        let gone = try #require(project.entries["gone"])
        #expect(repo.preview(gone, diff: true).lines.last?.text == "old")
        let nested = try Repository(root: repo.root.appendingPathComponent("docs")).scan()
        #expect(nested.changed.count == 2)
        #expect(nested.entries["page 1.md"] != nil)
    }
}

@Test func folderAndNewRepository() throws {
    try inFolder { repo in
        try repo.write("docs/日本語.md", "Hello\n")
        try repo.write("docs/empty", "")
        try repo.write("README.md", "hello")
        let folder = try repo.scan()
        #expect(folder.branch == nil)
        #expect(folder.fileCount == 3)
        #expect(folder.rows(changesOnly: false, expanded: [], query: "日本").map(\.id) == ["docs", "docs/日本語.md"])
        _ = try repo.git(["init", "-b", "first"])
        _ = try repo.git(["add", "docs"])
        let first = try repo.scan()
        #expect(first.totals.added == 2)
        #expect(first.entries["docs/empty"]?.change?.kind == .added)
        #expect(first.entries["README.md"]?.change?.kind == .untracked)
    }
}

@Test func ignoredFoldersLoadOneLevelAtATime() throws {
    try inFolder { repo in
        _ = try repo.git(["init", "-b", "main"])
        try repo.write(".gitignore", "*.log\nnode_modules/\n!keep.log\n")
        try repo.write("docs/debug.log", "ignored")
        try repo.write("docs/keep.log", "include")
        try repo.write("node_modules/pkg/index.js", "deep")
        try repo.write("node_modules/.metadata", "shallow")
        let normal = try repo.scan()
        #expect(normal.entries["node_modules"] == nil)
        let shown = try repo.scan(showingIgnoredIn: [])
        #expect(shown.entries["docs/debug.log"]?.ignored == true)
        #expect(shown.entries["docs/keep.log"]?.ignored == false)
        #expect(shown.entries["node_modules"]?.ignored == true)
        #expect(shown.entries["node_modules/pkg"] == nil)
        let expanded = try repo.scan(showingIgnoredIn: ["node_modules"])
        #expect(expanded.entries["node_modules/pkg"]?.folder == true)
        #expect(expanded.entries["node_modules/.metadata"]?.ignored == true)
        #expect(expanded.entries["node_modules/pkg/index.js"] == nil)
        #expect(expanded.changed == normal.changed)
        #expect(expanded.totals == normal.totals)
        #expect(expanded.fileCount == normal.fileCount)
        let nested = try Repository(root: repo.root.appendingPathComponent("docs")).scan(showingIgnoredIn: [])
        #expect(nested.entries["debug.log"]?.ignored == true)
    }
}
