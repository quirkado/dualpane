import Foundation

guard CommandLine.arguments.count == 2 else { fatalError("Ange en befintlig mapp under Testfiler") }
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let queries = ["", "fil", "övning", "fil 019", "saknas", "", "rap", "rapport"]
var loads: [Double] = [], filters: [Double] = [], counts: [Int] = []

func milliseconds(_ start: UInt64) -> Double {
    Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
}

for pass in 0..<6 {
    let start = DispatchTime.now().uptimeNanoseconds
    #if BASELINE
    let model = DirectoryModel(url: folder)
    try model.load()
    #else
    var model = try DirectoryListing.load(folder)
    #endif
    if pass > 0 { loads.append(milliseconds(start)) }
    var result: [Int] = []
    let filtering = DispatchTime.now().uptimeNanoseconds
    for query in queries {
        #if BASELINE
        // Matches the previous PanelView: filter followed by a locale-aware sort on each edit.
        let rows = model.entries.filter { query.isEmpty || $0.name.localizedStandardContains(query) }.sorted { a, b in
            if a.isDirectory != b.isDirectory { return a.isDirectory }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
        #else
        let rows = model.matching(query, by: .name, ascending: true)
        #endif
        result.append(rows.count)
    }
    if pass > 0 { filters.append(milliseconds(filtering)) }
    counts = result
}

func report(_ label: String, _ values: [Double]) {
    let values = values.sorted()
    print("\(label): median \(String(format: "%.1f", values[values.count / 2])) ms, max \(String(format: "%.1f", values.last!)) ms")
}
print("Rader per sökning: \(counts)")
report("Läsning + grundsortering", loads)
report("\(queries.count) sökningar", filters)
