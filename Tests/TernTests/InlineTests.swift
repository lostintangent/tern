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

@MainActor @Test func doubleClickAndEditWorkingRows() throws {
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
    host.click(at: point)
    let draft = try #require(workspace.draft)
    #expect(host.screen.contains("EDIT DIFF") && host.screen.contains("slow walk"))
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
