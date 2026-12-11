import Foundation

struct ReviewError: LocalizedError {
    var errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

struct Repository: Sendable {
    let root: URL

    init(root: URL) {
        // Foundation keeps /var and /tmp aliases, which O_NOFOLLOW_ANY correctly rejects.
        if let absolute = realpath(root.path, nil) {
            defer { free(absolute) }
            self.root = URL(filePath: String(cString: absolute), directoryHint: .isDirectory)
        } else { self.root = root }
    }

    func scan(showingIgnoredIn expanded: Set<String>? = nil) throws -> Project {
        guard (try? git(["rev-parse", "--is-inside-work-tree"]).utf8String) == "true\n" else {
            return try plainFolder()
        }
        let tip = try? git(["rev-parse", "--verify", "HEAD"]).utf8String
        let branch = (try? git(["symbolic-ref", "--short", "HEAD"]).utf8String.trimmingCharacters(in: .newlines))
            ?? tip.map { String($0.prefix(8)) } ?? "HEAD"
        var paths = Set(try git(["ls-files", "-cz", "--deduplicate", "--", "."]).fields)
        var changes = [String: Change]()
        if tip != nil {
            changes = try Self.parse(try git(["diff", "--raw", "--numstat", "-z", "--find-renames",
                                              "--relative", "--no-ext-diff", "--no-textconv", "HEAD", "--", "."]))
        } else {
            for path in paths {
                if FileManager.default.fileExists(atPath: root.appendingPathComponent(path).path) {
                    changes[path] = Change(kind: .added, counts: counts(path))
                } else { paths.remove(path) }
            }
        }
        for path in try git(["ls-files", "--others", "--exclude-standard", "-z", "--", "."]).fields {
            changes[path] = Change(kind: .untracked, counts: counts(path))
        }
        let ignored = try expanded.map { try ignoredPaths(expanded: $0) } ?? []
        return Project(branch: branch, paths: paths, changes: changes, ignored: ignored)
    }

    private func plainFolder() throws -> Project {
        var paths = Set<String>()
        let fm = FileManager.default
        _ = try fm.contentsOfDirectory(atPath: root.path)
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey]
        guard let files = fm.enumerator(at: root, includingPropertiesForKeys: keys) else {
            throw ReviewError("Couldn’t read this folder")
        }
        for case let file as URL in files {
            if [".git", ".build", "node_modules", ".DS_Store"].contains(file.lastPathComponent) {
                files.skipDescendants()
                continue
            }
            let info = try? file.resourceValues(forKeys: Set(keys))
            let directory = info?.isDirectory == true && info?.isSymbolicLink != true
            let path = String(file.path.dropFirst(root.path.count + (root.path == "/" ? 0 : 1)))
            paths.insert(path + (directory ? "/" : ""))
        }
        return Project(paths: paths)
    }

    /// Git emits all raw entries first, followed by numstat. Only the first two tabs delimit fields.
    static func parse(_ data: Data) throws -> [String: Change] {
        var fields = data.fields.makeIterator()
        func next() throws -> String {
            guard let path = fields.next() else { throw ReviewError("Incomplete Git output") }
            return path
        }
        var changes = [String: Change]()
        while let field = fields.next() {
            if field.hasPrefix(":") {
                let status = field.split(separator: " ").last?.prefix(1) ?? ""
                let kind = Change.Kind(rawValue: String(status)) ?? .modified
                let from = kind == .renamed ? try next() : nil
                changes[try next()] = Change(kind: kind, counts: Counts(), from: from)
            } else {
                let parts = field.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
                guard parts.count == 3 else { throw ReviewError("Unexpected Git line counts") }
                var path = String(parts[2])
                if path.isEmpty { _ = try next(); path = try next() }
                changes[path]?.counts = Counts(added: Int(parts[0]) ?? 0, removed: Int(parts[1]) ?? 0,
                                              binary: parts[0] == "-")
            }
        }
        return changes
    }

    func git(_ arguments: [String], limit: Int? = nil) throws -> Data {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/git")
        process.currentDirectoryURL = root
        process.arguments = ["--literal-pathspecs", "--no-optional-locks"] + arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        defer { if process.isRunning { process.terminate(); process.waitUntilExit() } }
        var output = Data()
        while let chunk = try pipe.fileHandleForReading.read(upToCount: 64 * 1024), !chunk.isEmpty {
            output.append(chunk)
            if let limit, output.count > limit {
                try pipe.fileHandleForReading.close()
                throw ReviewError("Diff too large to preview")
            }
        }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw ReviewError("Couldn’t read Git \(arguments[0])") }
        return output
    }
}

extension Data {
    var utf8String: String { String(decoding: self, as: UTF8.self) }
    var fields: [String] { split(separator: 0).map { String(decoding: $0, as: UTF8.self) } }
}
