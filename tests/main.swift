import Foundation

// Körs från projektroten. Varje körning skriver i en egen testmapp.

var failures = 0
func check(_ cond: Bool, _ name: String, detail: String = "") {
    if cond {
        print("PASS: \(name)")
    } else {
        failures += 1
        print("FAIL: \(name) \(detail)")
    }
}

let args = CommandLine.arguments
let fm = FileManager.default
let allowed = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Testfiler").resolvingSymlinksInPath().path
let base = URL(fileURLWithPath: args.dropFirst().first ?? allowed).resolvingSymlinksInPath()
guard base.path == allowed || base.path.hasPrefix(allowed + "/") else { fatalError("Testvägen måste ligga under projektets Testfiler") }
let testRoot = base.appendingPathComponent("kommando-\(UUID().uuidString)", isDirectory: true)
let ops = FileOperations()

func write(_ path: URL, _ content: String) throws {
    try content.data(using: .utf8)!.write(to: path)
}

let kalla = testRoot.appendingPathComponent("källa")
let mal = testRoot.appendingPathComponent("mål")
try fm.createDirectory(at: kalla, withIntermediateDirectories: true)
try fm.createDirectory(at: mal, withIntermediateDirectories: true)

// Mapp med undermappar, mellanslag och åäö
try fm.createDirectory(at: kalla.appendingPathComponent("min mapp/under mapp", isDirectory: true),
                       withIntermediateDirectories: true)
try write(kalla.appendingPathComponent("min mapp/under mapp/innerst fil.txt"), "djup")
try write(kalla.appendingPathComponent("min mapp/åäö-fil.txt"), "åäö")
try write(kalla.appendingPathComponent("fil med mellanslag.txt"), "mellanslag")
try write(kalla.appendingPathComponent("enkel.txt"), "enkel")

// TEST 1: kopia av mapp med undermappar, mellanslag och åäö
do {
    let r = ops.copy(sources: [kalla.appendingPathComponent("min mapp")], to: mal) { _ in .rename }
    let dest = mal.appendingPathComponent("min mapp")
    check(r.completed == 1 && r.errors.isEmpty, "Kopia av mapp: 1 objekt, inga fel", detail: "\(r.errors)")
    check(fm.fileExists(atPath: dest.appendingPathComponent("under mapp/innerst fil.txt").path),
          "Undermapp med mellanslag kopierad")
    check(fm.fileExists(atPath: dest.appendingPathComponent("åäö-fil.txt").path),
          "Fil med åäö kopierad")
    let data = (try? String(contentsOf: dest.appendingPathComponent("åäö-fil.txt"), encoding: .utf8)) ?? ""
    check(data == "åäö", "Innehåll i åäö-fil korrekt", detail: "fick \(data)")
}

// TEST 2: namnkrock – hoppa över (skriv aldrig över)
do {
    // Skapa en befintlig fil i målet så att krocken blir verklig
    try write(mal.appendingPathComponent("enkel.txt"), "befintlig")
    let r = ops.copy(sources: [kalla.appendingPathComponent("enkel.txt")], to: mal) { _ in .skip }
    check(r.skipped == 1 && r.completed == 0, "Krock: hoppa över", detail: "\(r)")
    check(!fm.fileExists(atPath: mal.appendingPathComponent("enkel (1).txt").path),
          "Ingen ny fil skapad vid skip")
    let kvar = (try? String(contentsOf: mal.appendingPathComponent("enkel.txt"), encoding: .utf8)) ?? ""
    check(kvar == "befintlig", "Befintlig fil i målet inte överskriven", detail: "fick \(kvar)")
}

// TEST 3: namnkrock – nytt namn
do {
    let r = ops.copy(sources: [kalla.appendingPathComponent("enkel.txt")], to: mal) { _ in .rename }
    let renamed = mal.appendingPathComponent("enkel (1).txt")
    check(r.completed == 1 && fm.fileExists(atPath: renamed.path),
          "Krock: nytt namn 'enkel (1).txt' skapad", detail: "\(r)")
    let data = (try? String(contentsOf: renamed, encoding: .utf8)) ?? ""
    check(data == "enkel", "Innehåll i omdöpt fil korrekt", detail: "fick \(data)")
}

// TEST 4: namnkrock – avbryt (senare objekt kopieras inte)
do {
    let r = ops.copy(sources: [kalla.appendingPathComponent("enkel.txt"),
                               kalla.appendingPathComponent("fil med mellanslag.txt")],
                     to: mal) { _ in .abort }
    check(r.aborted, "Krock: avbryt sätter aborted")
    check(!fm.fileExists(atPath: mal.appendingPathComponent("fil med mellanslag.txt").path),
          "Andra objektet kopierades inte efter avbrott")
}

// TEST 5: mapp kan inte kopieras in i sig själv
do {
    let mapp = mal.appendingPathComponent("min mapp")
    let innan = try fm.contentsOfDirectory(atPath: mapp.path)
    let r = ops.copy(sources: [mapp], to: mapp.appendingPathComponent("under mapp")) { _ in .rename }
    check(r.aborted && r.completed == 0, "Självkopia av mapp stoppad", detail: "\(r)")
    check(r.errors.contains { $0.contains("in i sig själv") }, "Felmeddelande nämner självkopia", detail: "\(r.errors)")
    let efter = try fm.contentsOfDirectory(atPath: mapp.path)
    check(innan == efter, "Inget ändrades vid stoppad självkopia")
}

// TEST 6: flytta fil – källan försvinner, målet finns
do {
    let src = kalla.appendingPathComponent("fil med mellanslag.txt")
    let r = ops.move(sources: [src], to: mal) { _ in .rename }
    check(r.completed == 1 && r.errors.isEmpty, "Flytta fil: lyckades", detail: "\(r.errors)")
    check(!fm.fileExists(atPath: src.path), "Källfilen är borta")
    check(fm.fileExists(atPath: mal.appendingPathComponent("fil med mellanslag.txt").path),
          "Målfilen finns")
}

// TEST 7: flytta med namnkrock – nytt namn
do {
    let src = kalla.appendingPathComponent("enkel.txt")
    let r = ops.move(sources: [src], to: mal) { _ in .rename }
    check(r.completed == 1 && fm.fileExists(atPath: mal.appendingPathComponent("enkel (2).txt").path),
          "Flytta krock: 'enkel (2).txt' skapad", detail: "\(r)")
    check(!fm.fileExists(atPath: src.path), "Källfilen är borta efter flytt")
}

// TEST 8: mapp kan inte flyttas in i sig själv
do {
    let mapp = mal.appendingPathComponent("min mapp")
    let r = ops.move(sources: [mapp], to: mapp) { _ in .rename }
    check(r.aborted && r.completed == 0, "Självflytt av mapp stoppad", detail: "\(r)")
    check(fm.fileExists(atPath: mapp.path), "Mappen finns fortfarande på sin plats")
}

// TEST 9: målmappen saknas
do {
    let r = ops.copy(sources: [kalla.appendingPathComponent("enkel.txt")],
                     to: testRoot.appendingPathComponent("finns-inte")) { _ in .rename }
    check(r.aborted && r.completed == 0, "Saknad målmapp stoppar operationen", detail: "\(r)")
}

do {
    let mapp = mal.appendingPathComponent("min mapp")
    let alias = testRoot.appendingPathComponent("genväg")
    try fm.createSymbolicLink(at: alias, withDestinationURL: mapp.appendingPathComponent("under mapp"))
    let r = ops.copy(sources: [mapp], to: alias) { _ in .rename }
    check(r.aborted && r.completed == 0, "Självkopia via symbolisk länk stoppad")
    let src = kalla.appendingPathComponent("länk.txt")
    let dest = mal.appendingPathComponent("länk.txt")
    try write(src, "källa")
    let missing = testRoot.appendingPathComponent("saknas")
    try fm.createSymbolicLink(atPath: dest.path, withDestinationPath: missing.path)
    let collision = ops.copy(sources: [src], to: mal) { _ in .skip }
    check(collision.skipped == 1 && (try? fm.destinationOfSymbolicLink(atPath: dest.path)) == missing.path,
          "Bruten länk räknas som krock och skrivs inte över")
}

do {
    let folder = testRoot.appendingPathComponent("sortering")
    try fm.createDirectory(at: folder.appendingPathComponent("Z mapp"), withIntermediateDirectories: true)
    for (file, content) in [("Övning 10.txt", "ganska lång övning"), ("Övning 2.txt", "två"), (".dold", "dold")] {
        try write(folder.appendingPathComponent(file), content)
    }
    var listing = try DirectoryListing.load(folder)
    check(listing.entries.map(\.name) == ["Z mapp", "Övning 2.txt", "Övning 10.txt"], "Dolda objekt utesluts; mappar först och naturlig nummerordning")
    let expected = ["Övning 10.txt", "Övning 2.txt"]
    check(listing.matching("OVNING", by: .size, ascending: false).map(\.name) == expected, "Sökning ignorerar skift/diakritik och behåller storleksordning")
    check(listing.matching("2", by: .size, ascending: false).first?.name == "Övning 2.txt", "Nästa sökning hittar rätt fil i cachad sortering")
    check(listing.matching("", by: .size, ascending: false).map(\.name) == ["Z mapp"] + expected, "Rensad sökning återställer samtliga objekt")
}

do {
    let folder = try ops.createFolder(in: testRoot, named: "Namnprov")
    let file = folder.appendingPathComponent("original.txt")
    try write(file, "original")
    let renamed = try ops.rename(file, to: "nytt åäö namn.txt")
    let payload = try String(contentsOf: renamed, encoding: .utf8)
    check(payload == "original" && !fm.fileExists(atPath: file.path), "Byt namn på fil, inklusive åäö och mellanslag")

    let caseOnly = try ops.rename(renamed, to: "NYTT åäö namn.txt")
    let items = try fm.contentsOfDirectory(atPath: folder.path)
    check(items == [caseOnly.lastPathComponent], "Byt enbart skiftläge på namn")
    let occupied = folder.appendingPathComponent("befintlig.txt")
    try write(occupied, "skyddad")
    let collision = try? ops.rename(caseOnly, to: occupied.lastPathComponent)
    let saved = try String(contentsOf: occupied, encoding: .utf8)
    check(collision == nil && saved == "skyddad" && fm.fileExists(atPath: caseOnly.path), "Namnbyte skriver inte över en befintlig fil")

    let invalidName = try? ops.rename(caseOnly, to: "../utanför.txt")
    check(invalidName == nil && fm.fileExists(atPath: caseOnly.path), "Namnbyte avvisar namn som innehåller en sökväg")
    let renamedFolder = try ops.rename(folder, to: "Omdöpt mapp")
    check(!fm.fileExists(atPath: folder.path) &&
          fm.fileExists(atPath: renamedFolder.appendingPathComponent(caseOnly.lastPathComponent).path),
          "Byt namn på mapp utan att tappa innehåll")
    let missing = testRoot.appendingPathComponent("saknad för papperskorg.txt")
    check(ops.trash([missing]).count == 1, "Misslyckad flytt till papperskorgen ger ett fel")
}

// Compare streamed metadata with Foundation's original immediate-child API, across batch boundaries.
do {
    let folder = try ops.createFolder(in: testRoot, named: "Metadata")
    let nested = try ops.createFolder(in: folder, named: "Bild.app")
    try write(nested.appendingPathComponent("inte en rad"), "barn")
    try write(folder.appendingPathComponent(".dold"), "osynlig")
    try fm.createSymbolicLink(at: folder.appendingPathComponent("alias"), withDestinationURL: nested)
    try fm.createSymbolicLink(at: folder.appendingPathComponent("bruten"), withDestinationURL: folder.appendingPathComponent("saknas"))
    for i in 0..<520 { try write(folder.appendingPathComponent("Övning \(i).txt"), "\(i)") }
    let keys: Set<URLResourceKey> = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
    let urls = try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)
    var listing = try DirectoryListing.load(folder)
    let byName = Dictionary(uniqueKeysWithValues: listing.entries.map { ($0.name, $0) })
    check(urls.count == byName.count && urls.allSatisfy { url in
        guard let file = byName[url.lastPathComponent], let v = try? url.resourceValues(forKeys: keys) else { return false }
        return file.url.path == url.path && file.isDirectory == (v.isDirectory ?? false) &&
            file.modified == (v.contentModificationDate ?? .distantPast) && file.size == Int64(v.fileSize ?? 0)
    }, "Strömmad katalog bevarar sökväg, typ, storlek och datum även för länkar och paket")
    let byNameOrder = listing.entries.map(\.name)
    let bySize = listing.matching("", by: .size, ascending: false)
    check(listing.matching("OVNING", by: .size, ascending: false).map(\.name) ==
          bySize.filter { $0.name.localizedStandardContains("OVNING") }.map(\.name), "Storlekssortering bevaras vid filtrering")
    check(listing.matching("", by: .name, ascending: true).map(\.name) == byNameOrder, "Rensning och återgång till namn återställer exakt ordning")
    let unreadable = try? DirectoryListing.load(folder.appendingPathComponent("saknas"))
    check(unreadable == nil, "Saknad katalog ger läsfel, inte en falsk tom lista")
}

do {
    let root = try ops.createFolder(in: testRoot, named: "Djupsökning")
    let outside = try ops.createFolder(in: testRoot, named: "Utanför")
    for dir in ["A/djup", "B", "Övning", "App.app", ".dold"] {
        try fm.createDirectory(at: root.appendingPathComponent(dir), withIntermediateDirectories: true)
    }
    for path in ["Övning.txt", "A/djup/Övning.txt", "B/Övning.txt", "App.app/Övning extra.txt",
                 ".dold/Övning.txt", "A/.Övning.txt"] {
        try write(root.appendingPathComponent(path), "test")
    }
    try write(outside.appendingPathComponent("Övning utanför.txt"), "test")
    try fm.createSymbolicLink(at: root.appendingPathComponent("Länk"), withDestinationURL: outside)
    let result = try DirectoryListing.search(root, query: "OVNING", cancelled: { false })
    let found = Set(result?.listing.entries.map { $0.location(relativeTo: root.path) + "/" + $0.name } ?? [])
    check(result?.skipped == false && found == ["./Övning.txt", "A/djup/Övning.txt", "B/Övning.txt",
                                               "./Övning", "App.app/Övning extra.txt"],
          "Djupsökning hittar filer, mappar och dubbletter utan att följa länkar eller dolda mappar", detail: "\(found)")
    check(result?.listing.entries.first?.isDirectory == true, "Sökträffar har korrekt typ och mappar kommer först")
    var checks = 0
    let cancelled = try DirectoryListing.search(root, query: "OVNING", cancelled: { checks += 1; return checks > 1 })
    check(cancelled == nil && checks > 1, "Avbruten sökning lämnar inga resultat")
    let missing = try? DirectoryListing.search(root.appendingPathComponent("saknas"), query: "OVNING", cancelled: { false })
    check(missing == nil, "Djupsökning i en saknad katalog ger läsfel")
}

print(failures == 0 ? "\nALLA TESTER PASSADE" : "\n\(failures) TESTER MISSLYCKADES")
exit(failures == 0 ? 0 : 1)
