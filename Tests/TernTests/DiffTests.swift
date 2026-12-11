import Testing
@testable import Tern

@Test func separateEditsLeaveTheWordsBetweenThemAlone() throws {
    let lines = Line.diff("""
        @@ -8 +8 @@
        -Keep the old route and the red flag.
        +Keep the new route and the blue flag.
        @@ -20,2 +20,2 @@
         And then…
        -Meet at the old café.
        +Meet at the new café.
        \\ No newline at end of file
        """)
    #expect(lines.count == 8)
    #expect(lines[1].emphasis.map { lines[1].text[$0] } == ["old", "red"])
    #expect(lines[2].emphasis.map { lines[2].text[$0] } == ["new", "blue"])
    #expect(lines[5].old == 21)
    #expect(lines[6].new == 21)
    #expect(lines[7].kind == .note)
}

@Test func longLinesSkipInlineComparison() {
    let long = String(repeating: "a", count: 5000)
    let lines = Line.diff("@@ -1 +1 @@\n-\(long)a\n+\(long)b\n")
    #expect(lines.count == 3)
    #expect(lines.allSatisfy { $0.emphasis.isEmpty })
}
