import Darwin
import Foundation

struct Document: Sendable {
    let path: String
    let bytes: Data
    let text: String
    let newline: String
    let editable: Bool
    let lineCount: Int

    init(_ bytes: Data, path: String) throws {
        guard !bytes.contains(0), let raw = String(data: bytes, encoding: .utf8) else {
            throw ReviewError("Binary or non-UTF-8 file")
        }
        self.path = path
        self.bytes = bytes
        newline = raw.contains("\r\n") ? "\r\n" : "\n"
        text = raw.replacing("\r\n", with: "\n")
        lineCount = bytes.count(where: { $0 == 10 }) + (bytes.isEmpty || bytes.last == 10 ? 0 : 1)
        let roundTrips = Data(text.replacing("\n", with: newline).utf8) == bytes
        editable = bytes.count <= 256 * 1024 && roundTrips && !text.contains("\r")
            && !text.unicodeScalars.contains { $0.value < 32 && $0 != "\t" && $0 != "\n" }
    }

    func offset(of line: Int) -> Int {
        guard line > 1 else { return 0 }
        var number = 1
        for (offset, character) in text.enumerated() where character == "\n" {
            number += 1
            if number == line { return offset + 1 }
        }
        return text.count
    }
}

extension Repository {
    /// Don’t follow a link into another project, even if a directory changed after the tree loaded.
    func openFile(_ path: String) throws -> FileHandle {
        let url = root.appendingPathComponent(path)
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW_ANY | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else {
            throw ReviewError(errno == ELOOP ? "Symbolic link · read-only" : "Can’t open this file")
        }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else {
            throw ReviewError("Only regular files can be previewed")
        }
        return file
    }

    func document(_ path: String) throws -> Document {
        let file = try openFile(path)
        let limit = 2 * 1024 * 1024
        let data = try file.read(upToCount: limit + 1) ?? Data()
        guard data.count <= limit else { throw ReviewError("File larger than 2 MiB · preview unavailable") }
        return try Document(data, path: path)
    }

    /// Untracked files have no numstat. Count the final unterminated line too, just as Git does.
    func counts(_ path: String) -> Counts {
        do {
            let file = try openFile(path)
            var lines = 0, last: UInt8?
            while let chunk = try file.read(upToCount: 64 * 1024), !chunk.isEmpty {
                if last == nil && chunk.prefix(8000).contains(0) { return Counts(binary: true) }
                lines += chunk.count(where: { $0 == 10 })
                last = chunk.last
            }
            return Counts(added: lines + (last == nil || last == 10 ? 0 : 1))
        } catch {
            return Counts(binary: true)
        }
    }
}

/// Make controls visible in filenames, source and patches. No project text becomes a terminal command.
extension String {
    var visible: String {
        var result = ""
        for scalar in unicodeScalars {
            switch scalar.value {
            case 9: result += "    "
            case 0..<32, 127...159: result += "�"
            default: result.unicodeScalars.append(scalar)
            }
        }
        return result
    }
}
