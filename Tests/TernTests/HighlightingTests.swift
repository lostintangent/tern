import Foundation
import Starling
import StarlingTesting
import Testing
@testable import Tern

@MainActor @Test func markdownWhileTypingAndSelecting() throws {
    let source = "Intro\nA **café** near the lake\n"
    let file = "notes.md"
    let document = try Document(Data(source.utf8), path: file)
    let workspace = Workspace(repository: Repository(root: .currentDirectory()))
    let change = Change(kind: .added, counts: Counts(added: 2))
    workspace.install(Project(branch: "main", paths: [file], changes: [file: change]))
    workspace.preview = Preview(document: document, lines: Line.source(source, added: true))
    workspace.line = 1
    let host = TestHost(size: Size(columns: 118, rows: 24)) { Window(workspace: workspace) }
    let point = try #require(host.point(of: "café"))
    host.click(at: point)
    host.type("new ")
    #expect(host.point(of: "new café") == point)
    #expect(host.terminal.style(at: point).attributes.contains(.bold))
    let unselected = host.terminal.style(at: point)
    for _ in 0..<4 { host.press(Key(.left, .shift)) }
    let selected = host.terminal.style(at: point)
    #expect(selected.background != unselected.background || selected.attributes.contains(.inverse))
    host.type("quiet ")
    #expect(workspace.draft?.text == "Intro\nA **quiet café** near the lake\n")
    host.press(Key("o", .control))
    let word = try #require(host.point(of: "quiet café"))
    #expect(host.terminal.style(at: word).attributes.contains(.bold))
    host.press(Key("e", .control))
    host.type(" by the *water*")
    let inserted = try #require(host.point(of: "water"))
    #expect(host.terminal.style(at: inserted).attributes.contains(.italic))
    host.press(Key(.backspace))
    #expect(!host.terminal.style(at: inserted).attributes.contains(.italic))
    host.press(Key("z", .control))
    #expect(host.terminal.style(at: inserted).attributes.contains(.italic))
    #expect(workspace.draft?.text == "Intro\nA **quiet café** near the lake by the *water*\n")
}

@MainActor @Test func codeKeepsItsSyntaxWhenTypingAndChangingTabs() throws {
    let samples = [
        ("page.js", "const path = 'Ridge'; // trail", "const", "'Ridge'"),
        ("page.TS", "export const path: string = 'Ridge'", "export", "'Ridge'"),
        ("Route.swift", "let path = \"Ridge\"", "let", "\"Ridge\""),
        ("route.json", "{\"path\": true}", "true", "\"path\""),
    ]
    for (file, text, keyword, string) in samples {
        let document = try Document(Data(text.utf8), path: file)
        let workspace = Workspace(repository: Repository(root: .currentDirectory()))
        let change = Change(kind: .added, counts: Counts(added: 1))
        workspace.install(Project(branch: "main", paths: [file], changes: [file: change]))
        workspace.preview = Preview(document: document, lines: Line.source(text, added: true))
        workspace.line = 0
        let host = TestHost(size: Size(columns: 105, rows: 22)) { Window(workspace: workspace) }
        func check() throws {
            let key = try #require(host.point(of: keyword))
            let literal = try #require(host.point(of: string))
            #expect(host.terminal.style(at: key).attributes.contains(.bold))
            #expect(host.terminal.style(at: key).foreground != host.terminal.style(at: literal).foreground)
        }
        try check()
        host.click(at: try #require(host.point(of: keyword)))
        host.type("x")
        #expect(!host.terminal.style(at: try #require(host.point(of: "x" + keyword))).attributes.contains(.bold))
        host.press(Key("z", .control))
        try check()
        host.press(Key("o", .control))
        try check()
        #expect(!workspace.showsDiff && workspace.draft?.text == text)
    }
}

@MainActor @Test func aFenceAboveTheDiffColorsBothSidesAndRespondsToEdits() throws {
    try inFolder { repo in
        let file = "guide.md"
        let prefix = "```swift\n" + String(repeating: "// context\n", count: 10)
        let original = prefix + "let oldPath = \"Brook\"\n```\n"
        let changed = prefix + "let newPath = \"Hill\"\n```\n"
        _ = try repo.git(["init", "-b", "main"])
        try repo.write(file, original)
        try repo.commit()
        try repo.write(file, changed)
        let workspace = Workspace(repository: repo)
        workspace.install(try repo.scan())
        let preview = repo.preview(try #require(workspace.entry))
        workspace.preview = preview
        workspace.line = preview.lines.first(where: { $0.kind == .addition })?.id
        let host = TestHost(size: Size(columns: 120, rows: 32), reduceMotion: true) { Window(workspace: workspace) }
        @MainActor func keyword(_ text: String) throws -> Bool {
            host.terminal.style(at: try #require(host.point(of: text))).attributes.contains(.bold)
        }
        #expect(!host.screen.contains("```swift"))
        #expect(try keyword("let oldPath"))
        #expect(try keyword("let newPath"))
        host.press(Key("d"))
        host.click(at: try #require(host.point(of: "```swift")))
        host.type("x")
        #expect(try !keyword("let newPath"))
        host.press(Key("o", .control))
        #expect(try !keyword("let newPath"))
        #expect(try keyword("let oldPath"))
        host.press(Key("z", .control))
        #expect(try keyword("let newPath"))
        #expect(workspace.draft?.text == changed)
    }
}
