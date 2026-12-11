import Foundation
import Starling
import StarlingTesting
import Testing
@testable import Tern

@MainActor @Test func editAcrossHunksPreservesHiddenText() throws {
    let original = "one\r\ntwo\r\nleave this alone\r\n\t四\r\n"
    let doc = try Document(Data(original.utf8), path: "page.md")
    let lines = Line.diff("@@ -1,2 +1,2 @@\n one\n-old\n+two\n@@ -4 +4 @@\n-before\n+\t四\n")
    let diff = try #require(InlineDiff(lines, document: doc, row: 3))
    let draft = Draft(doc, line: 2, inline: diff)
    draft.placeCursor(atColumn: 3)
    draft.insert("!\nextra")
    #expect(draft.line == 3)
    _ = draft.inlineKey(.down)
    #expect(draft.line == 5)
    draft.placeCursor(atColumn: 0)
    _ = draft.inlineKey(Key(.backspace))
    #expect(draft.text == "one\ntwo!\nextra\nleave this alone\n\t四\n")
    draft.placeCursor(atColumn: 4)
    draft.insert("第")
    let result = "one\ntwo!\nextra\nleave this alone\n\t第四\n"
    #expect(draft.text == result)
    draft.stepBack()
    #expect(!draft.text.contains("第"))
    draft.stepForward()
    draft.editWholeFile()
    #expect(draft.inline == nil && draft.text == result)
    #expect(draft.line == 5 && draft.text.dropFirst(draft.cursor).first == "四")
    try inFolder { repo in
        try repo.write(doc.path, original)
        try repo.save(draft.text, replacing: doc)
        #expect(try repo.document(doc.path).bytes == Data(result.replacing("\n", with: "\r\n").utf8))
    }
}

@MainActor @Test func clickAndEditWorkingRows() throws {
    let workspace = Workspace(repository: Repository(root: .currentDirectory()))
    let file = "README.md"
    let change = Change(kind: .modified, counts: Counts(added: 1, removed: 1))
    workspace.install(Project(branch: "main", paths: [file], changes: [file: change]))
    let doc = try Document(Data("intro\nfast walk\nend".utf8), path: file)
    let lines = Line.diff("@@ -1,3 +1,3 @@\n intro\n-slow walk\n+fast walk\n end\n")
    workspace.preview = Preview(document: doc, lines: lines)
    workspace.line = 2
    let host = TestHost(size: Size(columns: 104, rows: 23), reduceMotion: true) { Window(workspace: workspace) }
    host.press(Key("e"))
    #expect(workspace.draft == nil)
    let point = try #require(host.point(of: "fast walk"))
    host.click(at: point)
    let draft = try #require(workspace.draft)
    #expect(host.screen.contains("Diff") && host.screen.contains("slow walk"))
    #expect(host.point(of: "fast walk") == point)
    #expect(host.screen.contains("Change 1/1"))
    host.type("A ")
    host.press(.up)
    #expect(draft.line == 1)
    host.press(Key("e", .control))
    host.press(Key(.delete))
    #expect(draft.text == "introA fast walk\nend")
    host.press(Key("z", .control))
    #expect(draft.text == "intro\nA fast walk\nend")
    host.resize(to: Size(columns: 46, rows: 16))
    #expect(host.screen.contains("A fast walk"))
    host.press(Key("o", .control))
    #expect(draft.inline == nil)
    host.press(.escape)
    host.press(Key("d"))
    #expect(workspace.draft == nil)
    host.press(Key("E"))
    #expect(workspace.draft != nil && workspace.draft?.inline == nil)
}

@MainActor @Test func scrollAndTypeWithoutLeavingTheDiff() throws {
    let workspace = Workspace(repository: Repository(root: .currentDirectory()))
    let file = "README.md"
    let text = (1...4000).map { "Section \($0) of the guide" }.joined(separator: "\n")
    let doc = try Document(Data(text.utf8), path: file)
    let change = Change(kind: .untracked, counts: Counts(added: 4000))
    workspace.install(Project(branch: "main", paths: [file, "Other.md"], changes: [file: change]))
    workspace.preview = Preview(document: doc, lines: Line.source(text, added: true))
    workspace.line = 0
    let host = TestHost(size: Size(columns: 110, rows: 26)) { Window(workspace: workspace) }
    let top = try #require(host.point(of: "Section 1 "))
    // No test clock advance. A wheel movement must be visible on the first frame.
    host.scroll(.down, at: top)
    #expect(host.point(of: "Section 4 ") == top)
    let point = try #require(host.point(of: "Section 9 "))
    host.click(at: Point(column: point.column - 2, row: point.row))
    #expect(workspace.draft == nil && workspace.currentLine == 9)
    host.click(at: point)
    host.type("qn ")
    let draft = try #require(workspace.draft)
    #expect(host.point(of: "qn Section 9 ") == point)
    #expect(!host.didQuit)
    host.scroll(.down, at: point)
    #expect(host.point(of: "Section 7 ") == top)
    #expect(draft.line == 9)
    for _ in 0..<20 { host.scroll(.down, at: top) }
    let next = try #require(host.point(of: "Section 70 "))
    host.click(at: next)
    host.type("Two ")
    #expect(host.point(of: "Two Section 70 ") == next)
    #expect(draft.text.contains("qn Section 9 ") && draft.text.contains("Two Section 70 "))
    for _ in 0..<20 { host.scroll(.down, at: top) }
    host.paste("long ")
    #expect(host.screen.contains("Two long Section 70 "))
    let other = try #require(host.point(of: "Other.md"))
    host.click(at: other)
    #expect(workspace.dialog == .discard && workspace.selected == file)
    host.press(.escape)
    host.type("more ")
    #expect(draft.text.contains("Two long more Section 70 "))
    host.click(at: other)
    host.press(Key("d"))
    #expect(workspace.draft == nil && workspace.selected == "Other.md")
}

@MainActor @Test func clickWrappedTextAfterScrolling() throws {
    let workspace = Workspace(repository: Repository(root: .currentDirectory()))
    let text = """
    One
    Two
    Three
    Before the sun comes up, check the map and make sure you packed your raincoat.
    Follow the trail to the next crossing, then cross the river and turn left.
    """ + String(repeating: "\nAnother line", count: 50)
    let file = "guide.md"
    let doc = try Document(Data(text.utf8), path: file)
    let change = Change(kind: .added, counts: Counts(added: doc.lineCount))
    workspace.install(Project(branch: "main", paths: [file], changes: [file: change]))
    workspace.preview = Preview(document: doc, lines: Line.source(text, added: true))
    workspace.line = 0
    workspace.focus.current = .review
    let host = TestHost(size: Size(columns: 47, rows: 18)) { Window(workspace: workspace) }
    host.scroll(.down, at: try #require(host.point(of: "One")))
    let point = try #require(host.point(of: "river"))
    host.click(at: point)
    #expect(host.point(of: "river") == point)
    host.type("blue ")
    #expect(workspace.draft?.text.contains("cross the blue river") == true)
}
