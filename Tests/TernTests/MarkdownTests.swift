import Foundation
import Starling
import StarlingSyntax
import StarlingTesting
import Testing
@testable import Tern

@Test func fencesSurviveDiffGaps() throws {
    let source = "Intro\n~~~~swift\n# literal\n~~~\n**still literal**\n~~~~\n# Real\n```\nOpen"
    let syntax = try #require(SyntaxDocument(path: "Notes.MARKDOWN", text: source))
    #expect(syntax.tokens(line: 1).map(\.kind) == [.fence])
    #expect(syntax.tokens(line: 4).isEmpty)
    #expect(syntax.tokens(line: 5).map(\.kind) == [.fence])
    #expect(syntax.tokens(line: 6).map(\.kind) == [.heading])
    #expect(syntax.tokens(line: 8).isEmpty)
    #expect(SyntaxDocument(path: "notes.txt", text: source) == nil)
}

@MainActor @Test func markdownKeepsEverySourceCharacter() throws {
    let source = """
    ## On the trail
    - [x] **Download** the *offline* map for `Mt. 雪`.
    > Open [My walks](guide.md) or ~~reset~~.
    ```sh
    # no heading
    ```
    _One_ file_name_here and \\*literal\\*.
    """
    let workspace = Workspace(repository: Repository(root: .currentDirectory()))
    let path = "README.md"
    let document = try Document(Data(source.utf8), path: path)
    workspace.install(Project(branch: "main", paths: [path]))
    workspace.preview = Preview(document: document, lines: Line.source(source))
    let host = TestHost(size: Size(columns: 124, rows: 25)) { Window(workspace: workspace) }
    for line in source.split(separator: "\n") { #expect(host.screen.contains(line)) }
    func style(_ word: String) throws -> Style {
        host.terminal.style(at: try #require(host.point(of: word)))
    }
    #expect(try style("On the trail").attributes.contains(.bold))
    #expect(try style("[x]").attributes.contains(.bold))
    #expect(try style("Download").attributes.contains(.bold))
    #expect(try style("offline").attributes.contains(.italic))
    #expect(try style("My walks").attributes.contains(.underline))
    #expect(try style("reset").attributes.contains(.strikethrough))
    #expect(try style("Mt.").foreground != style("the *offline").foreground)
    #expect(try !style("no heading").attributes.contains(.bold))
    #expect(try style("One").attributes.contains(.italic))
    #expect(try !style("name_here").attributes.contains(.italic))
    #expect(try !style("literal").attributes.contains(.italic))
}

@MainActor @Test func wordChangesAndFindSurviveMarkdown() throws {
    let workspace = Workspace(repository: Repository(root: .currentDirectory()))
    let path = "notes.md"
    let change = Change(kind: .modified, counts: Counts(added: 1, removed: 1))
    workspace.install(Project(branch: "main", paths: [path], changes: [path: change]))
    let document = try Document(Data("See [new route](guide.md)\n".utf8), path: path)
    let lines = Line.diff("@@ -1 +1 @@\n-See [old route](guide.md)\n+See [new route](guide.md)\n")
    workspace.preview = Preview(document: document, lines: lines)
    workspace.line = 2
    workspace.focus.current = .review
    let host = TestHost(size: Size(columns: 110, rows: 22)) { Window(workspace: workspace) }
    let changed = try #require(host.point(of: "new route"))
    let base = try #require(host.point(of: "See [new"))
    let before = host.terminal.style(at: changed)
    #expect(before.attributes.contains(.underline))
    #expect(before.background != host.terminal.style(at: base).background)
    host.press(Key("f"))
    host.type("new route")
    let found = host.terminal.style(at: changed)
    #expect(found.attributes.contains([.inverse, .underline]))
    #expect(found.background == before.background)
    host.press(.escape)
    host.click(at: changed)
    host.type("long ")
    #expect(workspace.draft?.text == "See [long new route](guide.md)\n")
}
