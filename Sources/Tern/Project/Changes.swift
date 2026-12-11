import CoreServices
import Foundation

extension Workspace {
    /// macOS coalesces saves across the tree. A burst from a build can queue at most
    /// one scan behind the current one. An edit holds that scan until the draft closes.
    func watch() async {
        // A nested project and a linked worktree can have their index and refs outside the root.
        let root = repository.root.path
        let metadata = try? await background { [repository] in
            try repository.git(["rev-parse", "--path-format=absolute", "--git-dir", "--git-common-dir"])
                .utf8String.split(separator: "\n").map(String.init)
        }
        let roots = Set([root] + (metadata ?? []).filter { !$0.hasPrefix(root + "/") })
        let (events, continuation) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
        let observer = Changes(continuation, includeBuilds: showsIgnored)
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(observer).toOpaque(),
                                           retain: nil, release: nil, copyDescription: nil)
        let flags = UInt32(kFSEventStreamCreateFlagIgnoreSelf | kFSEventStreamCreateFlagFileEvents)
        guard let stream = FSEventStreamCreate(nil, { _, info, count, paths, _, _ in
            guard let info else { return }
            let observer = Unmanaged<Changes>.fromOpaque(info).takeUnretainedValue()
            let files = paths.assumingMemoryBound(to: UnsafePointer<CChar>.self)
            for i in 0..<count {
                let path = String(cString: files[i])
                if !observer.includeBuilds && (path.contains("/.build/") || path.contains("/node_modules/")) { continue }
                if path.contains("/.git/") && !path.hasSuffix("/HEAD") && !path.hasSuffix("/index")
                    && !path.contains("/.git/refs/") { continue }
                observer.continuation.yield()
                break
            }
        }, &context, Array(roots) as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            0.35, flags) else { return }
        FSEventStreamSetDispatchQueue(stream, DispatchQueue.main)
        defer {
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            withExtendedLifetime(observer) {}
        }
        guard FSEventStreamStart(stream) else { return }
        defer { FSEventStreamStop(stream) }
        for await _ in events {
            if draft == nil && !scanning { refresh += 1 }
            else { needsRefresh = true }
        }
    }
}

/// The callback and teardown run on the same main queue, with the context alive for both.
private final class Changes {
    let continuation: AsyncStream<Void>.Continuation
    let includeBuilds: Bool

    init(_ continuation: AsyncStream<Void>.Continuation, includeBuilds: Bool) {
        self.continuation = continuation
        self.includeBuilds = includeBuilds
    }
}
