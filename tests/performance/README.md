# Historical performance checks

The original Commander 1.2 measurements used an arm64 Mac mini running macOS 27.2.1, with 19,800 files and 200 folders on a local disk. These numbers describe that machine with warm caches. The first run with a new test identity took 2,267 ms to load the list and was excluded from the warm medians.

| Median duration | Before | After |
| --- | ---: | ---: |
| Read and sort, five runs | 119.0 ms | 95.6 ms |
| Eight queries, five runs | 77.0 ms | 64.8 ms |
| Accessible window after launch, three runs | 349 ms | 208 ms |
| All 20,000 items loaded | 357 ms | 273 ms |
| Type a query and wait for 100 matches | 192 ms | 107 ms |

The grid also responded to mouse wheel scrolling with 20,000 items. See [the 1.5 comparison](pass15/RESULTS.md) for later measurements.

## Run the model benchmark

Use a disposable local folder. The historical data, binaries and baseline source are separate from this repository. For the current model, run the following from the repository root after building the app.

```sh
swiftc -O Sources/Language.swift Sources/FileModel.swift tests/performance/main.swift -o build/perf-after
build/perf-after "$PWD/TestFiles/Samples/Project"
```

For a historical comparison, compile the earlier FileModel.swift with `-D BASELINE`. Use the same input directory for both runs. The queries now use English filenames.

Desktop checks need Accessibility permission. Use a test account and disposable data. They send mouse and keyboard events, change app preferences and move test items to Trash. The standard test suite does not require desktop access.
