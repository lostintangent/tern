import Foundation
import Starling
import StarlingTesting
import Testing
@testable import Tern

private final class TerminalTests {
    static var binary: String {
        Bundle(for: TerminalTests.self).bundleURL.deletingLastPathComponent().appending(path: "tern").path
    }
}

@Test func reviewAndEditInTerminal() async throws {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try fm.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: root) }
    let repo = Repository(root: root)
    _ = try repo.git(["init", "-b", "main"])
    try repo.write("docs/guide.md", "# First\n\nBefore\n")
    try repo.write("unchanged.txt", "quiet\n")
    try repo.commit()
    try repo.write("docs/guide.md", "# First\n\nAfter\n")

    let term = try PseudoTerminal(TerminalTests.binary, arguments: ["--reduce-motion", root.path],
                                  size: Size(columns: 100, rows: 24))
    try await term.wait(for: "After", timeout: .seconds(4))
    try await term.press(Key("c"))
    let changes = try await term.wait(for: "All files", timeout: .seconds(3))
    #expect(changes.contains("guide.md"))
    #expect(!changes.contains("unchanged"))
    try await term.press(Key("e"))
    let editing = try await term.wait(for: "Ln 3", timeout: .seconds(3))
    #expect(editing.contains("Diff") && editing.contains("Change 1/1"))
    #expect(editing.contains("Before") && editing.contains("After"))
    try await term.press(Key("e", .control), .enter)
    try await term.type("On disk")
    try await term.press(Key("s", .control))
    try await term.wait(for: "saved diff", timeout: .seconds(3)) {
        $0.screen.contains("+2 −1") && $0.screen.contains("On disk")
    }
    #expect(try repo.document("docs/guide.md").text == "# First\n\nAfter\nOn disk\n")
    try await repoChange(terminal: term, repo: repo)
    let status = try await term.quit(with: Key("q"))
    #expect(status == 0)
}

private func repoChange(terminal: PseudoTerminal, repo: Repository) async throws {
    try repo.write("docs/guide.md", "Agent edit\n")
    try await terminal.wait(for: "Agent edit", timeout: .seconds(4))
    try await terminal.press(Key("e"))
    try await terminal.wait(for: "Undo", timeout: .seconds(3))
    try await terminal.type("Draft ")
    try repo.write("docs/guide.md", "Another edit\n")
    try await terminal.press(Key("s", .control))
    try await terminal.wait(for: "File changed on disk", timeout: .seconds(3))
    #expect(try repo.document("docs/guide.md").text == "Another edit\n")
    try await terminal.press(.escape)
    try await terminal.wait(for: "Discard", timeout: .seconds(3))
    try await terminal.press(Key("d"))
    try await terminal.wait(for: "Another edit", timeout: .seconds(4))
}

@MainActor @Test func selectionAndScrollingInTheEditor() throws {
    let workspace = Workspace(repository: Repository(root: .currentDirectory()))
    let text = (1...40).map { "Line \($0)" }.joined(separator: "\n")
    let doc = try Document(Data(text.utf8), path: "notes.md")
    workspace.install(Project(branch: "main", paths: [doc.path]))
    workspace.preview = Preview(document: doc, lines: Line.source(text))
    workspace.line = 0
    let host = TestHost(size: Size(columns: 104, rows: 18), reduceMotion: true) {
        Window(workspace: workspace)
    }
    host.click(at: try #require(host.point(of: "Line 1")))
    let draft = try #require(workspace.draft)
    let point = try #require(host.point(of: "Line 1"))
    host.scroll(.down, at: point)
    #expect(host.point(of: "Line 4")?.row == point.row)
    #expect(draft.cursor == 0)
    host.press(Key(.right, .shift))
    host.press(.enter)
    #expect(draft.text.hasPrefix("\nine 1"))
    host.press(Key("z", .control))
    #expect(draft.text == text)
    #expect(draft.selection?.range == 0..<1)
    host.press(Key("y", .control))
    #expect(draft.text.hasPrefix("\nine 1"))
    host.paste("Café\n🪶")
    #expect(draft.text.hasPrefix("\nCafé\n🪶ine 1"))
}
