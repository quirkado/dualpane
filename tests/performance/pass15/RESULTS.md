# Commander 1.5 compared with 1.4

The signed apps used the same identifier, certificate, window size and local dataset of 19,800 files and 200 folders on an arm64 Mac mini running macOS 27.2.1. The first table shows warm medians from three launches per version. Search includes typing and waiting for the Accessibility tree to update.

| Measurement | 1.4 | 1.5 |
| --- | ---: | ---: |
| Accessible window | 228 ms | 217 ms |
| All 20,000 rows ready | 279 ms | 277 ms |
| Physical footprint after 250 ms with the full list | 65.91 MiB | 53.47 MiB |
| Type a query and wait for 100 matches | 112 ms | 99 ms |
| Signed Mach-O size in bytes | 441 968 | 275 184 |
| Swift source lines | 1 297 | 1 277 |

List readiness varied from 267 to 307 ms in 1.4 and 266 to 351 ms in 1.5. Startup times overlap. Memory figures use physical process footprint.

## AppKit harness

Three alternating processes per version ran five cycles each. Times are medians of process medians. Startup and memory were sampled once per process. Scrolling measures layout and display at a requested position.

| Operation | 1.4 ms | 1.5 ms |
| --- | ---: | ---: |
| Create window and panes | 32.451 | 35.021 |
| Load initial large list after construction | 87.953 | 87.486 |
| Filter to 100 rows | 62.054 | 45.031 |
| Clear filter | 48.488 | 6.915 |
| Three rapid changes and reset | 107.893 | 51.845 |
| Name ascending / descending | 0.108 / 2.464 | <0.001 / 2.480 |
| Size ascending / descending | 2.344 / 2.203 | 2.352 / 2.341 |
| Date ascending / descending | 0.888 / 1.002 | 0.907 / 1.044 |
| Small pane header sort by name / size / date | 0.015 / 0.147 / 0.020 | 0.014 / 0.122 / 0.019 |
| Compact list / grid / details | 8.067 / 4.588 / 17.697 | 4.814 / 4.537 / 16.184 |
| Scroll to row 19,900 and back | 3.387 | 3.304 |
| Scroll grid to item 19,900 | 0.116 | 0.111 |
| Select all 20,000 rows | 0.409 | 0.415 |
| Validate all menu commands 50 times | 0.089 | 0.061 |
| Quick Look count and 100 items from full selection | 60.621 | 1.087 |
| Open / close Quick Look | 1.203 | 1.237 |
| Switch panes twice | 0.037 | 0.036 |
| Resize and restore equal panes | 4.492 | 4.339 |
| Add favorite, open from other pane and remove | 13.028 | 9.969 |
| Back to large folder / forward to small folder | 107.006 / 9.021 | 112.583 / 5.569 |
| Create folder / rename / move file | 0.081 / 0.094 / 0.054 | 0.077 / 0.097 / 0.053 |
| Copy folder and verify 1 MiB of data | 0.268 | 0.264 |
| Conflict skip / rename / cancel | 0.030 / 0.203 / 0.021 | 0.030 / 0.199 / 0.021 |
| Prevent recursive move / move to Trash | 0.016 / 0.376 | 0.016 / 0.376 |

Physical footprint in MiB changed from 5.95 to 5.92 at startup, 49.24 to 36.81 after loading, 69.53 to 57.80 after switching views and 88.16 to 80.64 after five cycles. This includes AppKit and Quick Look caches.

## Desktop checks

One verified run per version included focus changes, input, confirmation dialogs and disk checks.

| Desktop action | 1.4 ms | 1.5 ms |
| --- | ---: | ---: |
| Quick Look preview / close | 447 / 493 | 416 / 500 |
| Drag nested folder from list to grid | 1 530 | 1 497 |
| Command-drag file in reverse | 1 673 | 1 673 |
| F2 rename / F7 new folder | 818 / 884 | 794 / 844 |
| Move two selected items to Trash | 291 | 278 |
| Double-click / parent folder | 497 / 322 | 488 / 335 |
| Open / cancel system folder picker | 1 218 / 624 | 1 602 / 640 |

## Implementation notes

Version 1.5 passed 38 file checks. It fetched metadata in batches of 256, shared parent paths, reused name order and one alternate sort, discarded obsolete searches and deferred grid creation. Quick Look reused the selection. Transfers kept counts instead of retaining processed URLs. The build used whole-module optimization and stripped unused code.

The original baseline, timing logs and 20,000-item dataset were local. The [harness](main.swift) expects TestFiles/Benchmark20k with exactly 100 matches for `file 019`. It links against all app sources except the entry point. Desktop probes need Accessibility permission and a separate test environment. See the [benchmark notes](../README.md).
