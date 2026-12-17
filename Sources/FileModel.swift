import Foundation

struct FileEntry: Equatable {
    static let keys: Set<URLResourceKey> = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
    let parent: URL
    let name: String
    let isDirectory: Bool
    let size: Int64
    let modified: Date

    var url: URL { parent.appendingPathComponent(name, isDirectory: isDirectory) }

    init(_ url: URL, in parent: URL) {
        let values = try? url.resourceValues(forKeys: Self.keys)
        self.parent = parent
        name = url.lastPathComponent
        isDirectory = values?.isDirectory ?? false
        size = Int64(values?.fileSize ?? 0)
        modified = values?.contentModificationDate ?? .distantPast
    }

    func location(relativeTo rootPath: String) -> String {
        let path = parent.path
        if path == rootPath { return "." }
        let prefix = rootPath == "/" ? "/" : rootPath + "/"
        return path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : path
    }
}

enum FileColumn: String, CaseIterable {
    case name, size, date
    var title: String { self == .name ? localized("Name") : self == .size ? localized("Size") : localized("Modified") }
}

/// A sorted snapshot of a directory or the matches from a recursive search.
struct DirectoryListing {
    let entries: [FileEntry]
    private var alternate: (column: FileColumn, ascending: Bool, files: [FileEntry])?

    init(_ entries: [FileEntry]) {
        self.entries = Self.sorted(entries, by: .name, ascending: true)
    }

    static func load(_ url: URL) throws -> Self {
        var error: Error?
        guard let iterator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(FileEntry.keys),
            options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants], errorHandler: { _, failure in error = failure; return false })
        else { throw CocoaError(.fileReadUnknown) }
        var files: [FileEntry] = []
        while autoreleasepool(invoking: {
            for _ in 0..<256 {
                guard let child = iterator.nextObject() as? URL else { return false }
                files.append(FileEntry(child, in: url))
            }
            return true
        }) {}
        if let error { throw error }
        return Self(files)
    }

    /// Walk on demand. Keep no index, and ask for file metadata only for matching names.
    static func search(_ root: URL, query: String, cancelled: () -> Bool) throws -> (listing: Self, skipped: Bool)? {
        var rootError: Error?
        var skipped = false
        guard let iterator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [],
            options: [.skipsHiddenFiles], errorHandler: { url, error in
                if url.path == root.path { rootError = error; return false }
                skipped = true
                return true
            }) else { throw CocoaError(.fileReadUnknown) }
        var matches: [FileEntry] = []
        while !cancelled() && autoreleasepool(invoking: {
            for _ in 0..<128 {
                guard let child = iterator.nextObject() as? URL else { return false }
                if child.lastPathComponent.localizedStandardContains(query) {
                    matches.append(FileEntry(child, in: child.deletingLastPathComponent()))
                }
            }
            return true
        }) {}
        if cancelled() { return nil }
        if let rootError { throw rootError }
        return (Self(matches), skipped)
    }

    mutating func matching(_ query: String, by column: FileColumn, ascending: Bool) -> [FileEntry] {
        let files: [FileEntry]
        if column == .name && ascending { files = entries }
        else if let alternate, alternate.column == column && alternate.ascending == ascending { files = alternate.files }
        else {
            files = Self.sorted(entries, by: column, ascending: ascending)
            alternate = (column, ascending, files)
        }
        return query.isEmpty ? files : files.filter { $0.name.localizedStandardContains(query) }
    }

    func isOrdered(by column: FileColumn, ascending: Bool) -> Bool {
        (column == .name && ascending) || (alternate?.column == column && alternate?.ascending == ascending)
    }

    private static func sorted(_ entries: [FileEntry], by column: FileColumn, ascending: Bool) -> [FileEntry] {
        entries.sorted { a, b in
            if a.isDirectory != b.isDirectory { return a.isDirectory }
            if column == .size && a.size != b.size { return ascending ? a.size < b.size : a.size > b.size }
            if column == .date && a.modified != b.modified { return ascending ? a.modified < b.modified : a.modified > b.modified }
            let nameAscending = column != .name || ascending
            return a.name.localizedStandardCompare(b.name) == (nameAscending ? .orderedAscending : .orderedDescending)
        }
    }
}
