import Foundation
import Starling
import StarlingTesting
import Testing
@testable import Tern

@MainActor @Test func ignoredEntriesAreMutedWithoutLabels() throws {
    let workspace = Workspace(repository: Repository(root: .currentDirectory()))
    workspace.showsIgnored = true
    workspace.install(Project(branch: "main", paths: ["README.md"], ignored: [".build/", ".build/state.json"]))
    let host = TestHost(size: Size(columns: 40, rows: 16), reduceMotion: true) {
        FileTree(workspace: workspace, width: 40)
    }
    let folder = try #require(host.point(of: ".build"))
    host.click(at: folder)
    let ignored = try #require(host.point(of: "state.json"))
    #expect(!host.screen.contains("ignored"))
    let normal = try #require(host.point(of: "README.md"))
    #expect(host.terminal.style(at: ignored).foreground != host.terminal.style(at: normal).foreground)
    host.click(at: try #require(host.point(of: "Changes")))
    #expect(host.screen.contains("No changes"))
    #expect(!host.screen.contains(".build"))
}

@MainActor @Test func searchAndEditFromTheSelectedLine() throws {
    let workspace = Workspace(repository: Repository(root: .currentDirectory()))
    workspace.install(Project(branch: "main", paths: ["docs/guide.md", "example.swift"]))
    let host = TestHost(size: Size(columns: 108, rows: 25), reduceMotion: true) {
        Window(workspace: workspace)
    }
    host.press(Key("/"))
    host.type("guide")
    host.press(.enter)
    #expect(workspace.selected == "docs/guide.md")
    let text = "# Rain\n\nClouds\nHeavy rain\n"
    let document = try Document(Data(text.utf8), path: "docs/guide.md")
    workspace.preview = Preview(document: document, lines: Line.source(text))
    host.click(at: try #require(host.point(of: "Clouds")))
    #expect(workspace.currentLine == 3 && workspace.draft != nil)
    host.press(.escape)
    host.press(Key("f"))
    host.type("rain")
    host.press(.down)
    #expect(workspace.currentLine == 4)
    host.press(.enter)
    host.resize(to: Size(columns: 48, rows: 18))
    #expect(host.screen.contains("Heavy rain"))
    host.press(Key("e"))
    #expect(workspace.draft?.line == 4)
    host.type("Very ")
    host.press(.escape)
    #expect(host.screen.contains("Save your changes?"))
    host.press(.escape)
    #expect(workspace.draft?.text.hasSuffix("Very Heavy rain\n") == true)
    host.press(.escape)
    host.press(Key("d"))
    #expect(workspace.draft == nil)
    #expect(host.screen.contains("Heavy rain"))
    host.press(.escape)
    #expect(host.screen.contains("guide.md"))
}
