import Darwin
import Foundation
import MachO
import Starling

/// Both entry points run the installer built into this executable. No check happens at launch.
enum Update {
    enum State: Equatable {
        case checking, current, installed(String), failed(String)
    }

    static var binary: URL {
        (Bundle.main.executableURL ?? URL(filePath: CommandLine.arguments[0])).resolvingSymlinksInPath()
    }

    static func run(capture: Bool) throws -> State {
        var size: UInt = 0
        guard let bytes = getsectiondata(#dsohandle.assumingMemoryBound(to: mach_header_64.self),
                                         "__TEXT", "__install_sh", &size) else {
            throw ReviewError("This build doesn’t include the installer.")
        }
        guard binary.lastPathComponent == "tern" else {
            throw ReviewError("Run the installer to update a renamed copy of Tern.")
        }
        let script = String(decoding: UnsafeBufferPointer(start: bytes, count: Int(size)), as: UTF8.self)
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sh")
        process.arguments = ["-c", script]
        process.environment = ProcessInfo.processInfo.environment.merging([
            "TERN_INSTALL_DIR": binary.deletingLastPathComponent().path,
            "TERN_CURRENT": version,
        ]) { _, value in value }
        process.standardInput = FileHandle.nullDevice
        let pipe = Pipe()
        if capture {
            process.standardOutput = pipe
            process.standardError = pipe
        }
        try process.run()
        let output = capture ? pipe.fileHandleForReading.readDataToEndOfFile().utf8String : ""
        process.waitUntilExit()
        let lines = output.split(separator: "\n")
        guard process.terminationStatus == 0 else {
            return .failed(lines.last.map { String($0).visible } ?? "Couldn’t update Tern.")
        }
        if let message = lines.first(where: { $0.hasPrefix("Updated Tern from ") }) {
            return .installed(String(message).visible)
        }
        return .current
    }

    /// Called after Starling has restored the terminal, with no editor open.
    static func restart() throws {
        let path = binary.path
        var args = ([path] + CommandLine.arguments.dropFirst()).map { strdup($0) }
        args.append(nil)
        defer { args.forEach { free($0) } }
        execv(path, args)
        throw ReviewError("Couldn’t restart. Open Tern again to use the update.")
    }
}

extension Workspace {
    func checkForUpdates() {
        guard draft == nil else { return }
        if dialog == nil { present(.update) } else { dialog = .update }
        if case .installed = update { return }
        guard update != .checking else { return }
        update = .checking
        Task {
            do { update = try await background { try Update.run(capture: true) } }
            catch { update = .failed(error.localizedDescription) }
        }
    }

    func restart(_ quit: () -> Void) {
        guard case .installed = update, draft == nil else { return }
        restartRequested = true
        quit()
    }
}

struct UpdateDialog: View {
    let workspace: Workspace
    @Environment(\.theme) private var theme
    @Environment(\.quit) private var quit

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Tern \(version)").bold().foregroundStyle(theme.accent)
            switch workspace.update {
            case .checking, nil:
                HStack(spacing: 1) { ProgressView(); Text("Checking for updates…") }
            case .current:
                Text("You’re up to date.").foregroundStyle(theme.green)
            case .installed(let result):
                Text(result).foregroundStyle(theme.green)
            case .failed(let message):
                Text(message).foregroundStyle(theme.red)
            }
            HStack(spacing: 2) {
                if case .installed = workspace.update {
                    Hint("↵", "Restart") { workspace.restart(quit) }
                }
                Hint("Esc", "Close", workspace.dismiss)
            }
        }
    }
}
