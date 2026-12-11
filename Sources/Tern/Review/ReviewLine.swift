import Starling

struct ReviewLine: View, Equatable {
    let line: Line
    let theme: Theme
    let double: Bool
    let digits: Int
    let active: Bool
    let needle: String
    let markdown: Bool

    private var ink: Color {
        switch line.kind {
        case .addition: theme.green
        case .deletion: theme.red
        case .header: theme.folder
        case .note: theme.muted
        case .context: .default
        }
    }

    private var fill: Color {
        switch line.kind {
        case .addition: theme.addition
        case .deletion: theme.deletion
        case .header: theme.panel
        default: active ? theme.raised : .default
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
        Text(n.map(String.init) ?? " ").foregroundStyle(active ? theme.accent : theme.muted)
            .frame(width: digits, alignment: .trailing)
    }

    private var text: Text {
        let value = line.text
        if !needle.isEmpty, let range = value.range(of: needle, options: .caseInsensitive) {
            let mark = Text(value[range]).bold().inverse()
            return (Text(value[..<range.lowerBound]) + mark + Text(value[range.upperBound...])).foregroundStyle(ink)
        }
        if !line.emphasis.isEmpty {
            let fill = line.kind == .addition ? theme.inserted : theme.removed
            var text = Text(""), start = value.startIndex
            for range in line.emphasis {
                text += Text(value[start..<range.lowerBound])
                text += Text(value[range]).background(fill).bold()
                start = range.upperBound
            }
            text += Text(value[start...])
            return text.foregroundStyle(ink)
        }
        if markdown && line.kind == .context && value.hasPrefix("#") {
            return Text(value).bold().foregroundStyle(theme.folder)
        }
        return Text(value.isEmpty ? " " : value).foregroundStyle(ink)
    }
}
