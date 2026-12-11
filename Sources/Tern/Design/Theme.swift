import Foundation
import Starling

/// The terminal owns the paper and ink. Lift surfaces from that pair and keep the same
/// visual hierarchy on light and dark paper. At low color depths, rely on marks and weight.
struct Theme: Equatable {
    let panel, raised, selection, rule, muted: Color
    let accent, folder, gold, green, red: Color
    let addition, deletion, inserted, removed: Color

    @MainActor init(_ environment: EnvironmentValues) {
        let dark = environment.colorScheme == .dark
        let depth = environment.capabilities.colorDepth
        let paper = environment.background ?? Color(hex: dark ? 0x1e1e1e : 0xffffff)
        let ink = environment.foreground ?? Color(hex: dark ? 0xf2f2f2 : 0x1d1d1f)
        func surface(_ color: Color, _ amount: Double) -> Color {
            depth > .ansi ? paper.mix(color, amount) : .default
        }
        func hue(_ night: UInt32, _ day: UInt32, _ ansi: UInt8) -> Color {
            guard depth > .ansi else { return depth == .none ? .default : .palette(ansi) }
            let base = Color(hex: dark ? night : day)
            let edge = dark ? Color(hex: 0xffffff) : Color(hex: 0)
            let ground = surface(ink, 0.10).light + 0.05
            var candidate = base
            for step in 1...20 {
                let level = candidate.light + 0.05
                if max(level, ground) / min(level, ground) >= 4.5 { break }
                candidate = base.mix(edge, Double(step) / 20)
            }
            return candidate
        }
        panel = surface(ink, 0.035)
        raised = surface(ink, 0.075)
        muted = depth > .ansi ? surface(ink, dark ? 0.64 : 0.70) : .default
        rule = surface(ink, 0.20)
        accent = hue(0xc2a5ff, 0x6533bb, 13)
        folder = hue(0x8fc7fb, 0x145993, 12)
        gold = hue(0xffc978, 0x975100, 3)
        green = hue(0x6addaa, 0x03683c, 2)
        red = hue(0xff909b, 0xb72b40, 1)
        selection = surface(accent, 0.21)
        addition = surface(green, 0.105)
        deletion = surface(red, 0.105)
        inserted = surface(green, 0.26)
        removed = surface(red, 0.26)
    }

    func status(_ kind: Change.Kind) -> Color {
        switch kind {
        case .added, .untracked: green
        case .deleted, .conflict: red
        case .modified: gold
        case .renamed: folder
        }
    }
}

private extension Color {
    func mix(_ color: Color, _ amount: Double) -> Color {
        guard case let .rgb(r, g, b) = self, case let .rgb(x, y, z) = color else { return .default }
        func mix(_ a: UInt8, _ b: UInt8) -> UInt8 {
            UInt8((Double(a) + (Double(b) - Double(a)) * amount).rounded())
        }
        return .rgb(mix(r, x), mix(g, y), mix(b, z))
    }

    var light: Double {
        guard case let .rgb(r, g, b) = self else { return 0 }
        func linear(_ channel: UInt8) -> Double {
            let value = Double(channel) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }
}

extension EnvironmentValues {
    var theme: Theme { Theme(self) }
}

extension Theme {
    @MainActor func stats(_ counts: Counts, zeros: Bool = true) -> Text {
        if counts.binary { return Text("binary").foregroundStyle(muted) }
        var text = Text("")
        if zeros || counts.added > 0 { text += Text("+\(counts.added)").foregroundStyle(green) }
        if zeros || counts.removed > 0 {
            if zeros || counts.added > 0 { text += Text(" ") }
            text += Text("−\(counts.removed)").foregroundStyle(red)
        }
        return text
    }

    @MainActor func tab(_ name: String, selected: Bool, action: @escaping @MainActor () -> Void) -> some View {
        Button(action: action) {
            Text(" \(name) ").bold(selected).foregroundStyle(selected ? accent : muted, hovered: .default)
                .background(selected ? selection : .default).underline(selected && selection == .default)
        }
    }
}
