import Foundation
import Starling
import StarlingTesting
import Testing
@testable import Tern

@MainActor @Test func editAcrossHunksPreservesHiddenText() throws {
    let original = "one\r\ntwo\r\nleave this alone\r\n\t四\r\n"
    let doc = try Document(Data(original.utf8), path: "page.md")
    let lines = Line.diff("@@ -1,2 +1,2 @@\n one\n-old\n+two\n@@ -4 +4 @@\n-before\n+\t四\n")
    let draft = try #require(Draft(doc, lines: lines, row: 3))
    draft.placeCursor(atColumn: 3)
    draft.insert("!\nextra")
    #expect(draft.line == 3)
    _ = draft.rowKey(.down)
    #expect(draft.line == 5)
    draft.placeCursor(atColumn: 0)
    _ = draft.rowKey(Key(.backspace))
    #expect(draft.text == "one\ntwo!\nextra\nleave this alone\n\t四\n")
    draft.placeCursor(atColumn: 4)
    draft.insert("第")
    let result = "one\ntwo!\nextra\nleave this alone\n\t第四\n"
    #expect(draft.text == result)
    draft.stepBack()
    #expect(!draft.text.contains("第"))
    draft.stepForward()
    #expect(draft.show(Line.source(doc.text), diff: false))
    #expect(draft.text == result && draft.buffer.row == 3)
    #expect(draft.line == 5 && draft.value.dropFirst(draft.cursor).first == "四")
    #expect(draft.show(lines, diff: true))
    #expect(draft.line == 5 && draft.value.dropFirst(draft.cursor).first == "四")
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
    #expect(!workspace.showsDiff && workspace.draft === draft)
    #expect(host.screen.contains("A fast walk") && !host.screen.contains("slow walk"))
    host.press(.escape)
    host.press(Key("d"))
    #expect(workspace.draft == nil)
    host.press(Key("E"))
    #expect(workspace.draft != nil && !workspace.showsDiff)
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

@MainActor @Test func bothTabsShareChangesAndKeepTheTree() throws {
    try inFolder { repo in
        let path = "guide.md", original = "before\none\ntwo\nthree\nafter\n"
        try repo.write(path, original)
        let workspace = Workspace(repository: repo)
        let change = Change(kind: .modified, counts: Counts(added: 1, removed: 1))
        workspace.install(Project(branch: "main", paths: [path, "other.txt"], changes: [path: change]))
        let diff = Line.diff("@@ -4 +4 @@\n-old\n+three\n")
        workspace.preview = Preview(document: try repo.document(path), lines: diff)
        workspace.line = 2
        let host = TestHost(size: Size(columns: 114, rows: 20), reduceMotion: true) { Window(workspace: workspace) }
        host.click(at: try #require(host.point(of: "three")))
        host.paste("new ")
        host.click(at: try #require(host.point(of: "File ")))
        let draft = try #require(workspace.draft)
        #expect(!workspace.showsDiff && !workspace.fullScreen && workspace.dialog == nil)
        #expect(host.screen.contains("other.txt") && host.screen.contains("new three"))
        #expect(!host.screen.contains("old") && !host.screen.contains(" EDIT "))
        host.press(Key("z", .control))
        #expect(!draft.dirty && !workspace.showsDiff)
        host.press(Key("y", .control))
        host.click(at: try #require(host.point(of: "before")))
        host.paste("first ")
        host.click(at: try #require(host.point(of: "Diff ")))
        #expect(workspace.showsDiff && workspace.dialog == nil && draft.line == 1)
        #expect(host.screen.contains("first before") && host.screen.contains("new three"))
        host.press(Key("z", .control))
        #expect(draft.line == 1 && workspace.showsDiff && !host.screen.contains("first before"))
        host.press(Key("y", .control))
        host.press(Key("o", .control))
        #expect(try repo.document(path).text == original)
        host.press(Key("s", .control))
        #expect(try repo.document(path).text == "first before\none\ntwo\nnew three\nafter\n")
        #expect(!workspace.wantsDiff && workspace.draft == nil && workspace.targetLine == 1)
    }
}

@MainActor @Test func selectionSpansFileLinesButNeverSkipsHiddenText() throws {
    let path = "guide.md", original = "One\nTwo\nThree\nFour"
    let workspace = Workspace(repository: Repository(root: .currentDirectory()))
    workspace.install(Project(paths: [path]))
    let doc = try Document(Data(original.utf8), path: path)
    workspace.preview = Preview(document: doc, lines: Line.source(original))
    workspace.line = 0
    let host = TestHost(size: Size(columns: 90, rows: 18)) { Window(workspace: workspace) }
    host.click(at: try #require(host.point(of: "Two")))
    let draft = try #require(workspace.draft)
    host.press(Key(.down, .shift))
    host.press(Key(.down, .shift))
    #expect(draft.selection?.range == 0..<10)
    #expect(!draft.dirty && draft.text == original)
    host.paste("Last ")
    #expect(draft.text == "One\nLast Four")
    host.press(Key("z", .control))
    #expect(!draft.dirty && draft.text == original && draft.selection?.range == 0..<10)
    host.click(at: try #require(host.point(of: "One")))
    host.press(.down)
    host.press(Key(.up, .shift))
    #expect(draft.selection?.range == 0..<4)
    host.press(Key(.backspace))
    #expect(draft.text == "Two\nThree\nFour")

    let lines = Line.diff("@@ -1 +1 @@\n-old\n+One\n@@ -4 +4 @@\n-end\n+Four\n")
    let separate = try #require(Draft(doc, lines: lines, row: 2))
    _ = separate.rowKey(Key(.down, .shift))
    #expect(separate.selection?.isInsertion == true && separate.text == original)
}

@MainActor @Test func caretRuleLeavesGitAndTextSelectionVisible() throws {
    let path = "note.txt", original = "Before\nAfter\n"
    let workspace = Workspace(repository: Repository(root: .currentDirectory()))
    let change = Change(kind: .added, counts: Counts(added: 2))
    workspace.install(Project(branch: "main", paths: [path], changes: [path: change]))
    let doc = try Document(Data(original.utf8), path: path)
    workspace.preview = Preview(document: doc, lines: Line.source(original, added: true))
    workspace.line = 0
    workspace.focus.current = .review
    let host = TestHost(size: Size(columns: 108, rows: 22)) { Window(workspace: workspace) }
    for diff in [true, false] {
        if !diff { host.press(Key("o", .control)) }
        let point = try #require(host.point(of: "Before"))
        let next = try #require(host.point(of: "After"))
        let rest = Point(column: point.column + 1, row: point.row)
        let background = host.terminal.style(at: next).background
        #expect(host.terminal.style(at: point).background == background)
        if diff {
            host.click(at: point)
            host.press(Key(.right, .shift))
        }
        #expect(host.terminal.style(at: point).attributes.contains(.inverse))
        #expect(!host.terminal.style(at: rest).attributes.contains(.inverse))
        #expect(host.terminal.style(at: rest).background == background)
        #expect(host.point(of: "▌")?.row == point.row)
    }
}

@MainActor @Test func typeInAnEmptyFileAndAtTheFinalLineBreak() throws {
    for original in ["", "First\n"] {
        let file = "guide.md"
        let doc = try Document(Data(original.utf8), path: file)
        let workspace = Workspace(repository: Repository(root: .currentDirectory()))
        workspace.install(Project(paths: [file]))
        workspace.preview = Preview(document: doc, lines: Line.source(original))
        workspace.line = 0
        let host = TestHost(size: Size(columns: 90, rows: 18)) { Window(workspace: workspace) }
        host.press(Key("e"))
        host.press(Key(.end, .control))
        host.type("Last")
        #expect(workspace.draft?.text == original + "Last")
        host.press(Key(.home, .control))
        #expect(workspace.draft?.line == 1 && workspace.draft?.cursor == 0)
    }
}
