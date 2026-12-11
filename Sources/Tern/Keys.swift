import Starling

extension Workspace {
    func zoom() {
        guard let entry, !entry.folder else { return }
        fullScreen.toggle()
        focus.current = .review
    }

    func press(_ key: Key, quit: () -> Void) -> KeyPress.Result {
        let interrupt = key == Key("c", .control)
        if let dialog {
            switch key {
            case Key("u") where dialog == .shortcuts: checkForUpdates()
            case .enter where dialog == .update: restart(quit)
            case Key("d") where dialog == .discard: leaveEditor()
            case Key("s") where dialog == .discard: save()
            case Key("s", .control) where dialog == .discard: save()
            case .escape, Key("c", .control), Key("?"), Key("q"): dismiss()
            default: break
            }
            return .handled
        }
        if let draft {
            switch key {
            case .escape, Key("c", .control): closeEditor()
            case Key("s", .control), Key("s", .super): save()
            case Key("z", .control), Key("z", .super): draft.stepBack()
            case Key("y", .control), Key("z", [.super, .shift]): draft.stepForward()
            case Key("o", .control): draft.editWholeFile()
            case .tab: draft.insert("    ")
            default: return .ignored
            }
            return .handled
        }
        if let find, focus.current == .find {
            switch key {
            case .escape, .enter, .tab, Key("c", .control): endFind()
            case .down: find.move(1, in: self)
            case .up: find.move(-1, in: self)
            default: return .ignored
            }
            return .handled
        }
        if focus.current == .search {
            switch key {
            case .escape, Key("c", .control): finishSearch(clear: true)
            case .enter, .tab, .down: finishSearch(clear: false)
            default: return .ignored
            }
            return .handled
        }
        if interrupt || key == Key("q") { quit(); return .handled }
        switch key {
        case Key("?"), Key(.function(1)): present(.shortcuts)
        case Key("u"): checkForUpdates()
        case Key("/"): focus.current = .search
        case Key("f"), Key("f", .control): startFind()
        case Key("i"): toggleIgnored()
        case Key("c"): filter(!changesOnly)
        case Key("n"): nextFile(1)
        case Key("p"): nextFile(-1)
        case Key("]"): moveHunk(1)
        case Key("["): moveHunk(-1)
        case Key("d"): showDiff(!showsDiff)
        case Key("z"): zoom()
        case Key("r"): refresh += 1
        case Key("e"): edit()
        case Key("E"): beginEditing(inline: false)
        case Key("y"):
            if focus.current == .review, let line, let lines = preview?.lines, lines.indices.contains(line) {
                copy(lines[line].text)
            } else if let selected { copy(selected) }
        case .escape:
            if focus.current == .review { focus.current = .files }
            else if !query.isEmpty { finishSearch(clear: true) }
        case .tab, Key(.tab, .shift):
            if focus.current == .review { focus.current = .files } else { enter() }
        case .left, Key("h"):
            if focus.current == .review { focus.current = .files } else { horizontal(false) }
        case .right, Key("l"): if focus.current != .review { horizontal(true) }
        case .enter: if focus.current == .review { edit() } else { enter() }
        case .home, Key("g"):
            if focus.current == .review { line = preview?.lines.first?.id } else { selected = rows.first?.id }
        case .end, Key("G"):
            if focus.current == .review { line = preview?.lines.last?.id } else { selected = rows.last?.id }
        default: return .ignored
        }
        return .handled
    }
}
