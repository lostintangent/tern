import Foundation
import Starling

nonisolated let version = "0.1.3"
let usage = """
Usage: tern [--changes] [--reduce-motion] [folder or file]
       tern update

Review the working tree against HEAD, or browse any folder.
Click text or press e to type in Diff or File. Ctrl-S saves and Ctrl-O switches tabs.
Press ? for shortcuts or q to quit while browsing.
"""

if CommandLine.arguments.dropFirst().first == "update" {
    guard CommandLine.arguments.count == 2 else { fail("Usage: tern update") }
    do {
        if case .failed = try Update.run(capture: false) { exit(1) }
        exit(0)
    } catch { fail(error.localizedDescription) }
}

var changesOnly = false, reduceMotion = false, literal = false
var path: String?
for argument in CommandLine.arguments.dropFirst() {
    if !literal {
        switch argument {
        case "--version": print("tern \(version)"); exit(0)
        case "-h", "--help": print(usage); exit(0)
        case "-c", "--changes": changesOnly = true; continue
        case "--reduce-motion": reduceMotion = true; continue
        case "--": literal = true; continue
        default: if argument.hasPrefix("-") { fail(usage) }
        }
    }
    guard path == nil else { fail(usage) }
    path = argument
}

let location = URL(filePath: path ?? ".").standardizedFileURL
var directory: ObjCBool = false
guard FileManager.default.fileExists(atPath: location.path, isDirectory: &directory) else {
    fail("No such file or directory: \(location.path.visible)")
}
let repository = Repository(root: directory.boolValue ? location : location.deletingLastPathComponent())
let file = directory.boolValue ? nil : location.lastPathComponent
guard isatty(STDIN_FILENO) != 0 && isatty(STDOUT_FILENO) != 0 else { fail("Open Tern in a terminal.") }

do {
    let workspace = Workspace(repository: repository, changesOnly: changesOnly, file: file)
    try await Tern.run(reduceMotion: reduceMotion) {
        Tern(workspace: workspace)
    }
    if workspace.restartRequested { try Update.restart() }
} catch { fail(error.localizedDescription) }

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}
