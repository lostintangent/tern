import Starling

struct ReviewLine: View, Equatable {
    let line: Line
    let theme: Theme
    let double: Bool
    let digits: Int
    let active: Bool
    let needle: String
    let syntax: LineSyntax?

    var ink: Color {
        switch line.kind {
        case .addition: theme.green
        case .deletion: theme.red
        case .header: theme.folder
        case .note: theme.muted
        case .context: .default
        }
    }

    var fill: Color {
        switch line.kind {
        case .addition: theme.addition
        case .deletion: theme.deletion
        case .header: theme.panel
        default: .default
        }
    }

    var body: some View {
        HStack(alignment: .top) {
            Text(active ? "▌" : " ").foregroundStyle(theme.accent).bold().layoutPriority(2)
            if line.kind == .header {
                Text(" \(line.text)").foregroundStyle(ink).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                gutter.layoutPriority(1)
                text.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.trailing, 1).background(fill)
    }

    var gutterColumns: Int { 3 + (digits + 1) * (double ? 2 : 1) }

    var gutter: some View {
        let sign = line.kind == .addition ? "+" : line.kind == .deletion ? "−" : " "
        return HStack(spacing: 1) {
            if double { number(line.old) }
            number(line.new ?? (double ? nil : line.old))
            Text("\(sign) ").bold().foregroundStyle(ink)
        }.lineLimit(1)
    }

    private func number(_ n: Int?) -> some View {
        Text(n.map(String.init) ?? " ").foregroundStyle(theme.muted)
            .frame(width: digits, alignment: .trailing)
    }

    var text: Text {
        let value = line.text
        guard !value.isEmpty else { return Text(" ") }
        let match = needle.isEmpty ? nil : value.range(of: needle, options: .caseInsensitive)
        let fill = line.kind == .addition ? theme.inserted : theme.removed
        // Split only where Git or Find has marked the source. Syntax can then
        // style the same characters without dropping either highlight.
        func piece(_ part: Substring) -> Text {
            if part.isEmpty { return Text("") }
            if line.emphasis.isEmpty && match == nil { return Text(part) }
            let range = part.startIndex..<part.endIndex
            var result = Text(""), start = part.startIndex
            func append(_ end: String.Index, changed: Bool) {
                guard start < end else { return }
                let slice = start..<end
                var text = Text(value[slice])
                if let match, match.overlaps(slice) {
                    let found = match.clamped(to: slice)
                    text = Text(value[start..<found.lowerBound]) + Text(value[found]).bold().inverse()
                        + Text(value[found.upperBound..<end])
                }
                result += changed ? text.background(fill).bold() : text
                start = end
            }
            for word in line.emphasis where word.overlaps(range) {
                let clipped = word.clamped(to: range)
                append(clipped.lowerBound, changed: false)
                append(clipped.upperBound, changed: true)
            }
            append(part.endIndex, changed: false)
            return result
        }
        if let syntax, line.kind != .note {
            return syntax.styled(value, theme: theme, piece: piece).foregroundStyle(ink)
        }
        return piece(value[...]).foregroundStyle(ink)
    }
}
