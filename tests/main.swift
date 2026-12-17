import Foundation


var failures = 0
func check(_ cond: Bool, _ name: String, detail: String = "") {
    if cond {
        print("PASS: \(name)")
    } else {
        failures += 1
        print("FAIL: \(name) \(detail)")
    }
}

check(Language.system.resolved(["sv-SE"]) == .sv, "Swedish system language")
check(Language.system.resolved(["fr-FR", "sv"]) == .en, "Unsupported primary language falls back to English")
check(Language.system.resolved([]) == .en, "Empty language list falls back to English")
check(Language.en.resolved(["sv"]) == .en && Language.sv.resolved(["en"]) == .sv, "Explicit choice overrides the system")
let args = CommandLine.arguments
let fm = FileManager.default
let allowed = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("TestFiles").resolvingSymlinksInPath().path
let base = URL(fileURLWithPath: args.dropFirst().first ?? allowed).resolvingSymlinksInPath()
guard base.path == allowed || base.path.hasPrefix(allowed + "/") else { fatalError("Test path must be inside TestFiles") }
let testRoot = base.appendingPathComponent("run-\(UUID().uuidString)", isDirectory: true)
let ops = FileOperations()

func write(_ path: URL, _ content: String) throws {
    try content.data(using: .utf8)!.write(to: path)
}

let sourceRoot = testRoot.appendingPathComponent("source")
let destinationRoot = testRoot.appendingPathComponent("destination")
try fm.createDirectory(at: sourceRoot, withIntermediateDirectories: true)
try fm.createDirectory(at: destinationRoot, withIntermediateDirectories: true)

try fm.createDirectory(at: sourceRoot.appendingPathComponent("my folder/sub folder", isDirectory: true),
                       withIntermediateDirectories: true)
try write(sourceRoot.appendingPathComponent("my folder/sub folder/nested file.txt"), "deep")
try write(sourceRoot.appendingPathComponent("my folder/åäö-file.txt"), "åäö")
try write(sourceRoot.appendingPathComponent("file with spaces.txt"), "spaces")
try write(sourceRoot.appendingPathComponent("simple.txt"), "simple")

do {
    let r = ops.copy(sources: [sourceRoot.appendingPathComponent("my folder")], to: destinationRoot) { _ in .rename }
    let dest = destinationRoot.appendingPathComponent("my folder")
    check(r.completed == 1 && r.errors.isEmpty, "One folder copied without errors", detail: "\(r.errors)")
    check(fm.fileExists(atPath: dest.appendingPathComponent("sub folder/nested file.txt").path),
          "Subfolder with spaces copied")
    check(fm.fileExists(atPath: dest.appendingPathComponent("åäö-file.txt").path),
          "Unicode filename copied")
    let data = (try? String(contentsOf: dest.appendingPathComponent("åäö-file.txt"), encoding: .utf8)) ?? ""
    check(data == "åäö", "Unicode content preserved", detail: "got \(data)")
}

do {
    try write(destinationRoot.appendingPathComponent("simple.txt"), "existing")
    let r = ops.copy(sources: [sourceRoot.appendingPathComponent("simple.txt")], to: destinationRoot) { _ in .skip }
    check(r.skipped == 1 && r.completed == 0, "Skip a name conflict", detail: "\(r)")
    check(!fm.fileExists(atPath: destinationRoot.appendingPathComponent("simple (1).txt").path),
          "Skipping creates no file")
    let remaining = (try? String(contentsOf: destinationRoot.appendingPathComponent("simple.txt"), encoding: .utf8)) ?? ""
    check(remaining == "existing", "Existing destination remains untouched", detail: "got \(remaining)")
}

do {
    let r = ops.copy(sources: [sourceRoot.appendingPathComponent("simple.txt")], to: destinationRoot) { _ in .rename }
    let renamed = destinationRoot.appendingPathComponent("simple (1).txt")
    check(r.completed == 1 && fm.fileExists(atPath: renamed.path),
          "Rename creates simple (1).txt", detail: "\(r)")
    let data = (try? String(contentsOf: renamed, encoding: .utf8)) ?? ""
    check(data == "simple", "Renamed copy retains its content", detail: "got \(data)")
}

do {
    let r = ops.copy(sources: [sourceRoot.appendingPathComponent("simple.txt"),
                               sourceRoot.appendingPathComponent("file with spaces.txt")],
                     to: destinationRoot) { _ in .abort }
    check(r.aborted, "Cancel marks the operation as aborted")
    check(!fm.fileExists(atPath: destinationRoot.appendingPathComponent("file with spaces.txt").path),
          "Cancel skips subsequent items")
}

do {
    let folder = destinationRoot.appendingPathComponent("my folder")
    let before = try fm.contentsOfDirectory(atPath: folder.path)
    let r = ops.copy(sources: [folder], to: folder.appendingPathComponent("sub folder")) { _ in .rename }
    check(r.aborted && r.completed == 0, "Cannot copy a folder into itself", detail: "\(r)")
    check(r.errors.contains { $0.contains("into itself") }, "Error explains recursive copy", detail: "\(r.errors)")
    let after = try fm.contentsOfDirectory(atPath: folder.path)
    check(before == after, "Failed recursive copy changes nothing")
}

do {
    let src = sourceRoot.appendingPathComponent("file with spaces.txt")
    let r = ops.move(sources: [src], to: destinationRoot) { _ in .rename }
    check(r.completed == 1 && r.errors.isEmpty, "File moved successfully", detail: "\(r.errors)")
    check(!fm.fileExists(atPath: src.path), "Source removed")
    check(fm.fileExists(atPath: destinationRoot.appendingPathComponent("file with spaces.txt").path),
          "Destination exists")
}

do {
    let src = sourceRoot.appendingPathComponent("simple.txt")
    let r = ops.move(sources: [src], to: destinationRoot) { _ in .rename }
    check(r.completed == 1 && fm.fileExists(atPath: destinationRoot.appendingPathComponent("simple (2).txt").path),
          "Move creates simple (2).txt on conflict", detail: "\(r)")
    check(!fm.fileExists(atPath: src.path), "Source removed after move")
}

do {
    let folder = destinationRoot.appendingPathComponent("my folder")
    let r = ops.move(sources: [folder], to: folder) { _ in .rename }
    check(r.aborted && r.completed == 0, "Cannot move a folder into itself", detail: "\(r)")
    check(fm.fileExists(atPath: folder.path), "Original folder remains in place")
}

do {
    let r = ops.copy(sources: [sourceRoot.appendingPathComponent("simple.txt")],
                     to: testRoot.appendingPathComponent("missing")) { _ in .rename }
    check(r.aborted && r.completed == 0, "Missing destination stops the operation", detail: "\(r)")
}

do {
    let folder = destinationRoot.appendingPathComponent("my folder")
    let alias = testRoot.appendingPathComponent("shortcut")
    try fm.createSymbolicLink(at: alias, withDestinationURL: folder.appendingPathComponent("sub folder"))
    let r = ops.copy(sources: [folder], to: alias) { _ in .rename }
    check(r.aborted && r.completed == 0, "Symlink cannot bypass the recursive copy check")
    let src = sourceRoot.appendingPathComponent("link.txt")
    let dest = destinationRoot.appendingPathComponent("link.txt")
    try write(src, "source")
    let missing = testRoot.appendingPathComponent("missing")
    try fm.createSymbolicLink(atPath: dest.path, withDestinationPath: missing.path)
    let collision = ops.copy(sources: [src], to: destinationRoot) { _ in .skip }
    check(collision.skipped == 1 && (try? fm.destinationOfSymbolicLink(atPath: dest.path)) == missing.path,
          "A broken link counts as a conflict and is preserved")
}

do {
    let folder = testRoot.appendingPathComponent("sorting")
    try fm.createDirectory(at: folder.appendingPathComponent("Z folder"), withIntermediateDirectories: true)
    for (file, content) in [("Résumé 10.txt", "a longer example"), ("Résumé 2.txt", "two"), (".hidden", "hidden")] {
        try write(folder.appendingPathComponent(file), content)
    }
    var listing = try DirectoryListing.load(folder)
    check(listing.entries.map(\.name) == ["Z folder", "Résumé 2.txt", "Résumé 10.txt"], "Hidden items excluded and folders first in natural order")
    let expected = ["Résumé 10.txt", "Résumé 2.txt"]
    check(listing.matching("RESUME", by: .size, ascending: false).map(\.name) == expected, "Case and accent insensitive search preserves size order")
    check(listing.matching("2", by: .size, ascending: false).first?.name == "Résumé 2.txt", "Next search reuses cached sort order")
    check(listing.matching("", by: .size, ascending: false).map(\.name) == ["Z folder"] + expected, "Clearing search restores every item")
}

do {
    let folder = try ops.createFolder(in: testRoot, named: "RenameTest")
    let file = folder.appendingPathComponent("original.txt")
    try write(file, "original")
    let renamed = try ops.rename(file, to: "new åäö name.txt")
    let payload = try String(contentsOf: renamed, encoding: .utf8)
    check(payload == "original" && !fm.fileExists(atPath: file.path), "Rename accepts Unicode and spaces")

    let caseOnly = try ops.rename(renamed, to: "NEW åäö name.txt")
    let items = try fm.contentsOfDirectory(atPath: folder.path)
    check(items == [caseOnly.lastPathComponent], "Case-only rename succeeds")
    let occupied = folder.appendingPathComponent("existing.txt")
    try write(occupied, "protected")
    let collision = try? ops.rename(caseOnly, to: occupied.lastPathComponent)
    let saved = try String(contentsOf: occupied, encoding: .utf8)
    check(collision == nil && saved == "protected" && fm.fileExists(atPath: caseOnly.path), "Rename preserves existing files")

    let invalidName = try? ops.rename(caseOnly, to: "../outside.txt")
    check(invalidName == nil && fm.fileExists(atPath: caseOnly.path), "Rename rejects paths")
    let renamedFolder = try ops.rename(folder, to: "Renamed folder")
    check(!fm.fileExists(atPath: folder.path) &&
          fm.fileExists(atPath: renamedFolder.appendingPathComponent(caseOnly.lastPathComponent).path),
          "Folder rename preserves contents")
    let missing = testRoot.appendingPathComponent("missing trash target.txt")
    check(ops.trash([missing]).count == 1, "Failed move to Trash returns an error")
}

// Compare streamed metadata with Foundation's original immediate-child API, across batch boundaries.
do {
    let folder = try ops.createFolder(in: testRoot, named: "Metadata")
    let nested = try ops.createFolder(in: folder, named: "Image.app")
    try write(nested.appendingPathComponent("not a row"), "child")
    try write(folder.appendingPathComponent(".hidden"), "invisible")
    try fm.createSymbolicLink(at: folder.appendingPathComponent("alias"), withDestinationURL: nested)
    try fm.createSymbolicLink(at: folder.appendingPathComponent("broken"), withDestinationURL: folder.appendingPathComponent("missing"))
    for i in 0..<520 { try write(folder.appendingPathComponent("Résumé \(i).txt"), "\(i)") }
    let keys: Set<URLResourceKey> = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
    let urls = try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)
    var listing = try DirectoryListing.load(folder)
    let byName = Dictionary(uniqueKeysWithValues: listing.entries.map { ($0.name, $0) })
    check(urls.count == byName.count && urls.allSatisfy { url in
        guard let file = byName[url.lastPathComponent], let v = try? url.resourceValues(forKeys: keys) else { return false }
        return file.url.path == url.path && file.isDirectory == (v.isDirectory ?? false) &&
            file.modified == (v.contentModificationDate ?? .distantPast) && file.size == Int64(v.fileSize ?? 0)
    }, "Streamed metadata matches Foundation for links and packages")
    let byNameOrder = listing.entries.map(\.name)
    let bySize = listing.matching("", by: .size, ascending: false)
    check(listing.matching("RESUME", by: .size, ascending: false).map(\.name) ==
          bySize.filter { $0.name.localizedStandardContains("RESUME") }.map(\.name), "Filtering preserves size order")
    check(listing.matching("", by: .name, ascending: true).map(\.name) == byNameOrder, "Clearing search restores name order")
    let unreadable = try? DirectoryListing.load(folder.appendingPathComponent("missing"))
    check(unreadable == nil, "Missing directory reports a read error")
}

do {
    let root = try ops.createFolder(in: testRoot, named: "RecursiveSearch")
    let outside = try ops.createFolder(in: testRoot, named: "Outside")
    for dir in ["A/deep", "B", "Résumé", "App.app", ".hidden"] {
        try fm.createDirectory(at: root.appendingPathComponent(dir), withIntermediateDirectories: true)
    }
    for path in ["Résumé.txt", "A/deep/Résumé.txt", "B/Résumé.txt", "App.app/Résumé extra.txt",
                 ".hidden/Résumé.txt", "A/.Résumé.txt"] {
        try write(root.appendingPathComponent(path), "test")
    }
    try write(outside.appendingPathComponent("Résumé outside.txt"), "test")
    try fm.createSymbolicLink(at: root.appendingPathComponent("Link"), withDestinationURL: outside)
    let result = try DirectoryListing.search(root, query: "RESUME", cancelled: { false })
    let found = Set(result?.listing.entries.map { $0.location(relativeTo: root.path) + "/" + $0.name } ?? [])
    check(result?.skipped == false && found == ["./Résumé.txt", "A/deep/Résumé.txt", "B/Résumé.txt",
                                               "./Résumé", "App.app/Résumé extra.txt"],
          "Recursive search finds duplicate names and skips links and hidden items", detail: "\(found)")
    check(result?.listing.entries.first?.isDirectory == true, "Search results have the correct type and list folders first")
    var checks = 0
    let cancelled = try DirectoryListing.search(root, query: "RESUME", cancelled: { checks += 1; return checks > 1 })
    check(cancelled == nil && checks > 1, "Cancelled search returns no results")
    let missing = try? DirectoryListing.search(root.appendingPathComponent("missing"), query: "RESUME", cancelled: { false })
    check(missing == nil, "Recursive search reports missing directories")
}

do {
    let left = testRoot.appendingPathComponent("watch-left")
    let right = testRoot.appendingPathComponent("watch-right")
    for folder in [left, right] { try fm.createDirectory(at: folder, withIntermediateDirectories: false) }
    let file = left.appendingPathComponent("move.txt")
    try write(file, "test")
    let source = DirectoryWatcher(left), destination = DirectoryWatcher(right)
    var leftChanges = 0, rightChanges = 0
    source?.onChange = { leftChanges += 1 }
    destination?.onChange = { rightChanges += 1 }
    try fm.moveItem(at: file, to: right.appendingPathComponent("moved.txt"))
    for i in 0..<20 { try write(right.appendingPathComponent("copy-\(i)"), "test") }
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.6))
    check(leftChanges == 1 && rightChanges == 1, "External move updates both folders and batches rapid additions")
    source?.beginRead()
    destination?.beginRead()
    try fm.removeItem(at: right.appendingPathComponent("moved.txt"))
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.6))
    check(source?.needsRead == false && destination?.needsRead == true && rightChanges == 2,
          "Only the changed folder needs another read")
}

print(failures == 0 ? "\nALL TESTS PASSED" : "\n\(failures) TESTS FAILED")
exit(failures == 0 ? 0 : 1)
