import Foundation
import Observation
import Starling
import StarlingSyntax

@MainActor @Observable
final class Workspace {
    enum Pane { case files, review, search, find, editor, dialog }
    enum Dialog { case shortcuts, discard, update }

    let repository: Repository
    let focus = Focus<Pane>(.files)
    var dialog: Dialog?
    var update: Update.State?
    var restartRequested = false
    var previousPane = Pane.files
    var treeWidth: Int?
    var fullScreen = false
    var notice: String?
    var error: String?

    private(set) var project = Project()
    var refresh = 0
    private(set) var generation = 0
    var scanning = true
    var needsRefresh = false
    var changesOnly: Bool
    var showsIgnored = false
    var expanded = Set<String>()
    var query = "" { didSet { if oldValue != query { rebuild(pickFile: true) } } }
    private(set) var rows: [Entry] = []
    var selected: String? {
        didSet {
            if selected != oldValue {
                wantsDiff = true
                resetPreview()
                editWhenReady = false
            }
        }
    }
    var entry: Entry? { selected.flatMap { project.entries[$0] } }
    var wantsDiff = true
    var showsDiff: Bool { wantsDiff && entry?.change != nil }
    private(set) var syntax: SyntaxDocument?
    var preview: Preview? {
        didSet {
            guard let preview, let selected else { syntax = nil; return }
            if oldValue?.document?.bytes != preview.document?.bytes || oldValue == nil {
                syntax = SyntaxDocument(path: selected, text: preview.document?.text ?? "")
            }
        }
    }
    var line: Int?
    var reviewScroll = ScrollPosition()
    var draft: Draft?
    var find: Find?
    var editWhenReady = false
    var targetLine: Int?
    func treeColumns(in width: Int) -> Int {
        guard width >= 75, !fullScreen else { return 0 }
        let preferred = treeWidth ?? min(46, max(28, width * 31 / 100))
        return min(max(24, preferred), width - 42)
    }
    var currentLine: Int? {
        guard let line, let lines = draft?.buffer.rows ?? preview?.lines, lines.indices.contains(line) else { return nil }
        return lines[line...].lazy.compactMap(\.new).first ?? lines[...line].reversed().lazy.compactMap(\.new).first
    }

    init(repository: Repository, changesOnly: Bool = false, file: String? = nil) {
        self.repository = repository
        self.changesOnly = changesOnly
        self.selected = file
    }

    func scan() async {
        scanning = true
        needsRefresh = false
        defer {
            if !Task.isCancelled {
                scanning = false
                if needsRefresh && draft == nil { refresh += 1 }
            }
        }
        do {
            let folders = showsIgnored ? expanded : nil
            let result = try await background { [repository] in try repository.scan(showingIgnoredIn: folders) }
            guard !Task.isCancelled else { return }
            guard draft == nil else { needsRefresh = true; return }
            install(result)
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription; scanning = false }
        }
    }

    func install(_ result: Project) {
        error = nil
        scanning = false
        let previous = changesOnly ? Set(project.changed) : []
        project = result
        if result.branch == nil { changesOnly = false }
        if generation == 0 {
            let readme = result.entries["README.md"]
            let start = readme?.change != nil ? readme?.id : result.changed.first ?? readme?.id
            if selected == nil { selected = start }
        }
        if let selected { expanded.formUnion(result.ancestors(of: selected)) }
        if changesOnly {
            for path in result.changed where !previous.contains(path) {
                expanded.formUnion(result.ancestors(of: path))
            }
        }
        rebuild(pickFile: true)
        generation += 1
    }

    func rebuild(pickFile: Bool = false) {
        rows = project.rows(changesOnly: changesOnly, expanded: expanded, query: query)
        if !rows.contains(where: { $0.id == selected }) {
            selected = (pickFile ? rows.first { !$0.folder } : nil)?.id ?? rows.first?.id
        }
        if focus.current == .find && find == nil { focus.current = .review }
        if selected == nil || entry?.folder == true, focus.current == .review { focus.current = .files }
    }

    func present(_ dialog: Dialog) {
        previousPane = focus.current ?? .files
        self.dialog = dialog
        focus.current = .dialog
    }

    func dismiss() {
        if dialog == .discard { draft?.afterClosing = nil }
        focus.current = previousPane
        dialog = nil
    }

    func copy(_ text: String) {
        Clipboard.copy(text)
        notice = "Copied"
    }
}

/// Git and file reads can block. Keep them off both the frame loop and Swift’s cooperative pool.
func background<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
    try await withCheckedThrowingContinuation { continuation in
        DispatchQueue.global(qos: .userInitiated).async {
            continuation.resume(with: Result(catching: work))
        }
    }
}
