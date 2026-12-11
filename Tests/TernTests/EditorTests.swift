import Foundation
import Testing
@testable import Tern

@Test func preservesLineEndingsAndPermissions() throws {
    try inFolder { repo in
        try repo.write("page.md", "a\r\nb\r\n")
        let url = repo.root.appendingPathComponent("page.md")
        let fm = FileManager.default
        try fm.setAttributes([.posixPermissions: 0o750], ofItemAtPath: url.path)
        let original = try repo.document("page.md")
        #expect(original.text == "a\nb\n")
        try repo.save("a\nnew\n", replacing: original)
        #expect(try Data(contentsOf: url) == Data("a\r\nnew\r\n".utf8))
        let attributes = try fm.attributesOfItem(atPath: url.path)
        #expect(attributes[.posixPermissions] as? Int == 0o750)
        #expect(throws: ReviewError.self) { try repo.save("stale", replacing: original) }
        #expect(try repo.document("page.md").text == "a\nnew\n")
    }
}

@Test func linksAndNonTextAreReadOnly() throws {
    try inFolder { repo in
        try repo.write("binary", "a\0b")
        try repo.write("text", "secret")
        try FileManager.default.createSymbolicLink(at: repo.root.appendingPathComponent("link"),
                                                   withDestinationURL: repo.root.appendingPathComponent("text"))
        #expect(throws: ReviewError.self) { try repo.document("link") }
        #expect(throws: ReviewError.self) { try repo.document("binary") }
        #expect(try !Document(Data("a\nb\r\n".utf8), path: "a").editable)
    }
}
