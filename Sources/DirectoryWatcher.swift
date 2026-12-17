import Foundation

/// Start before enumeration so changes during the first read are also recorded.
/// After initialization all state is accessed on the main queue.
final class DirectoryWatcher {
    private let source: DispatchSourceFileSystemObject
    private var scheduled = false
    private var dirty = false
    var needsRead: Bool { dirty && !scheduled }
    var onChange: (() -> Void)?

    init?(_ url: URL) {
        let fd = open(url.path, O_EVTONLY | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd, eventMask: .write, queue: .main)
        source.setCancelHandler { close(fd) }
        source.setEventHandler { [weak self] in self?.recordChange() }
        source.resume()
    }

    deinit { source.cancel() }

    func beginRead() { dirty = false }

    private func recordChange() {
        dirty = true
        guard !scheduled else { return }
        scheduled = true
        // Bound latency even when a large copy keeps producing events.
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(200)) { [weak self] in
            guard let self else { return }
            scheduled = false
            if dirty { onChange?() }
        }
    }
}
