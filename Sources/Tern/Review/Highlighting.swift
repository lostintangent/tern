import Foundation
import Starling
import StarlingSyntax

extension SyntaxDocument {
    convenience init?(path: String, text: String) {
        guard let language = Language(named: (path as NSString).pathExtension) else { return nil }
        self.init(text, language: language)
    }
}

extension Theme {
    var syntax: SyntaxStyles {
        SyntaxStyles { kind, text in
            switch kind {
            case .keyword, .listMarker, .quoteMarker, .taskMarker: text.bold().foregroundStyle(accent)
            case .string, .codeSpan: text.foregroundStyle(gold)
            case .heading: text.bold().foregroundStyle(folder)
            case .linkLabel: text.underline().foregroundStyle(folder)
            case .comment, .linkDestination, .fence: text.foregroundStyle(muted)
            default: SyntaxStyles.standard.styled(text, as: kind)
            }
        }
    }
}

/// Carry the context of the source file into a row that may start in the
/// middle of a fence or comment. Token ranges must refer to the displayed
/// string, since the gutter omits Git marks and tabs display as spaces.
struct LineSyntax: Equatable, Sendable {
    let language: Language
    let state: LineState

    init?(_ syntax: SyntaxDocument?, line: Int?, deleted: LineState? = nil) {
        guard let syntax else { return nil }
        language = syntax.language
        state = line.map { syntax.state(before: max(0, $0 - 1)) } ?? deleted ?? .start
    }

    @MainActor
    func styled(_ value: String, theme: Theme, piece: (Substring) -> Text = { Text($0) }) -> Text {
        guard value.utf8.count <= 16_384 else { return piece(value[...]) }
        let styles = theme.syntax
        var state = state, result = Text(""), start = value.startIndex
        for line in value.split(separator: "\n", omittingEmptySubsequences: false) {
            let scan = language.tokens(in: line, after: state)
            state = scan.state
            for token in scan.tokens {
                if token.range.lowerBound > start { result += piece(value[start..<token.range.lowerBound]) }
                result += styles.styled(piece(value[token.range]), as: token.kind)
                start = token.range.upperBound
            }
        }
        if start < value.endIndex { result += piece(value[start...]) }
        return result
    }
}

extension Preview {
    /// The old side of a patch can have different open fences or comments.
    /// Fill gaps from unchanged source lines and read only the old side of
    /// each hunk. This runs with the Git read, never in the scroll loop.
    mutating func indexDeletions(in path: String) {
        guard let language = Language(named: (path as NSString).pathExtension),
              lines.contains(where: { $0.kind == .deletion }) else { return }
        let source = document?.text.split(separator: "\n", omittingEmptySubsequences: false) ?? []
        var old = 1, new = 1, state = LineState.start
        for row in lines {
            let gap = row.old.map { $0 - old } ?? row.new.map { $0 - new } ?? 0
            if gap > 0 {
                for index in (new - 1)..<(new - 1 + gap) where source.indices.contains(index) {
                    state = language.tokens(in: source[index], after: state).state
                }
                old += gap
                new += gap
            }
            if let number = row.old {
                if row.kind == .deletion && state != .start { deletedStates[number] = state }
                state = language.tokens(in: row.text[...], after: state).state
                old = number + 1
            }
            if let number = row.new { new = number + 1 }
        }
    }
}
