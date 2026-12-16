import Foundation
import Darwin

enum CollisionChoice { case skip, rename, abort }

struct OperationResult {
    var completed = 0, renamed = 0, skipped = 0
    var errors: [String] = []
    var aborted = false
}

struct FileOperations {
    var fileManager: FileManager = .default

    private struct NameError: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    private func child(of parent: URL, named name: String) throws -> URL {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              name != ".", name != "..", !name.contains("/"), !name.utf8.contains(0)
        else { throw NameError(localized("Enter a valid file or folder name without a slash.")) }
        return parent.appendingPathComponent(name)
    }

    func createFolder(in parent: URL, named name: String) throws -> URL {
        let folder = try child(of: parent, named: name)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: false)
        return folder
    }

    func rename(_ source: URL, to name: String) throws -> URL {
        let target = try child(of: source.deletingLastPathComponent(), named: name)
        if source.lastPathComponent.utf8.elementsEqual(name.utf8) { return source }
        // Exclusive rename is atomic, and also lets APFS rename just the case of a name.
        let error = source.withUnsafeFileSystemRepresentation { from in
            target.withUnsafeFileSystemRepresentation { to in
                guard let from, let to else { return EINVAL }
                return renamex_np(from, to, UInt32(RENAME_EXCL)) == 0 ? 0 : errno
            }
        }
        if error == EEXIST { throw NameError(localized("A file or folder named “%@” already exists.", name)) }
        if error != 0 { throw NSError(domain: NSPOSIXErrorDomain, code: Int(error)) }
        return target
    }

    func trash(_ sources: [URL]) -> [String] {
        sources.compactMap { source in
            do {
                try fileManager.trashItem(at: source, resultingItemURL: nil)
                return nil
            } catch {
                return "\(source.lastPathComponent) · \(error.localizedDescription)"
            }
        }
    }

    private func exists(_ url: URL) -> Bool {
        var info = stat()
        return url.withUnsafeFileSystemRepresentation { path in
            guard let path else { return false }
            return lstat(path, &info) == 0
        }
    }

    private func uniqueURL(in dir: URL, base: String) -> URL {
        let dot = base.lastIndex(of: ".")
        let split = dot.flatMap { $0 == base.startIndex ? nil : $0 } ?? base.endIndex
        var i = 1
        while true {
            let candidate = dir.appendingPathComponent("\(base[..<split]) (\(i))\(base[split...])")
            if !exists(candidate) { return candidate }
            i += 1
        }
    }

    private func validationError(sources: [URL], destination: URL) -> String? {
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: destination.path, isDirectory: &isDir), isDir.boolValue else {
            return localized("Could not find the destination folder (%@).", destination.path)
        }
        let dest = destination.resolvingSymlinksInPath().standardizedFileURL
        let caseSensitive = (try? dest.resourceValues(forKeys: [.volumeSupportsCaseSensitiveNamesKey]))?.volumeSupportsCaseSensitiveNames != false
        func normalized(_ url: URL) -> String {
            let path = url.path.precomposedStringWithCanonicalMapping
            return caseSensitive ? path : path.folding(options: .caseInsensitive, locale: nil)
        }
        let destPath = normalized(dest)
        for source in sources {
            var srcIsDir: ObjCBool = false
            guard fileManager.fileExists(atPath: source.path, isDirectory: &srcIsDir), srcIsDir.boolValue else { continue }
            let sourcePath = normalized(source.resolvingSymlinksInPath().standardizedFileURL)
            if sourcePath == destPath || destPath.hasPrefix(sourcePath == "/" ? "/" : sourcePath + "/") {
                return localized("Cannot copy or move “%@” into itself (%@).", source.lastPathComponent, destination.path)
            }
        }
        return nil
    }

    private func perform(sources: [URL],
                         to destination: URL,
                         operation: (URL, URL) throws -> Void,
                          resolve: (URL) -> CollisionChoice) -> OperationResult {
        var result = OperationResult()
        if let error = validationError(sources: sources, destination: destination) {
            result.aborted = true
            result.errors.append(error)
            return result
        }
        for source in sources {
            let base = source.lastPathComponent
            let original = destination.appendingPathComponent(base)
            var target = original
            if exists(original) {
                switch resolve(original) {
                case .skip: result.skipped += 1; continue
                case .abort: result.aborted = true; return result
                case .rename: target = uniqueURL(in: destination, base: base)
                }
            }
            do {
                try operation(source, target)
                result.completed += 1
                if original != target { result.renamed += 1 }
            } catch {
                result.errors.append(localized("Could not process %@ (%@)", base, error.localizedDescription))
            }
        }
        return result
    }

    func copy(sources: [URL], to destination: URL, resolve: (URL) -> CollisionChoice) -> OperationResult {
        perform(sources: sources, to: destination, operation: fileManager.copyItem(at:to:), resolve: resolve)
    }

    func move(sources: [URL], to destination: URL, resolve: (URL) -> CollisionChoice) -> OperationResult {
        perform(sources: sources, to: destination, operation: fileManager.moveItem(at:to:), resolve: resolve)
    }
}
