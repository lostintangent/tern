import Foundation

extension Repository {
    /// Git decides what is ignored, including nested negations and global excludes.
    /// An ignored directory is a single record. Read only the next level as it opens.
    func ignoredPaths(expanded: Set<String>) throws -> Set<String> {
        let prefix = String(try git(["rev-parse", "--show-prefix"]).utf8String.dropLast())
        let status = try git(["status", "--porcelain=v1", "-z", "--no-renames", "--ignored=matching",
                              "--untracked-files=normal", "--", "."])
        var paths = Set<String>()
        func add(_ path: String) {
            guard !path.isEmpty, paths.insert(path).inserted, path.hasSuffix("/") else { return }
            let folder = String(path.dropLast())
            guard expanded.contains(folder) else { return }
            let url = root.appendingPathComponent(folder)
            let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey]
            guard let children = try? FileManager.default.contentsOfDirectory(at: url,
                                                       includingPropertiesForKeys: keys) else { return }
            for child in children where child.lastPathComponent != ".git" {
                let info = try? child.resourceValues(forKeys: Set(keys))
                let directory = info?.isDirectory == true && info?.isSymbolicLink != true
                add(path + child.lastPathComponent + (directory ? "/" : ""))
            }
        }
        let marker = "!! " + prefix
        for record in status.fields where record.hasPrefix(marker) {
            add(String(record.dropFirst(marker.count)))
        }
        return paths
    }
}
