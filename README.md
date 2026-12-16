# DualPane


DualPane is a Mac file manager with two folders open side by side. I like being able to see where a file is going before I move it. Each pane has its own search field, so you can find a file on the left and look for the destination on the right without losing either result.

![DualPane 1.6 showing the Project and Material folders side by side](docs/dualpane.png)

## Run it on your Mac

You'll need Swift and the macOS SDK. Run `xcode-select --install` if you need Apple's command line tools. From the project folder, run

```sh
./build.sh
open DualPane.app
```

The script compiles the app and its tests directly with `swiftc`. You don't need an Xcode project or a package manager. The optional [film renderer](Intro/) is separate from the app build.

## Language

DualPane follows the primary macOS language. It uses Swedish for Swedish systems and English otherwise. In **DualPane > Language**, choose English, Swedish or Use System Language. The choice takes effect immediately and is saved on this Mac. Changing languages reopens both folders and clears temporary searches and selections. System dialogs and file size formatting may still follow macOS.

## Try it with a few files

Make a copy of [the sample folders](TestFiles/Samples) before trying moves or renames. Open **Project** in one pane and **Material** in the other. Select `Brief.txt` in Project and press F5. Both folders contain that name. You can give the copy a new name, skip it or cancel. The existing file stays in place.

| Action | Shortcut |
| --- | --- |
| Switch panes | Tab |
| Open an item or go up a folder | Return or ⌘↑ |
| Preview with Quick Look | Space or F3 |
| Rename | F2 |
| Copy or move to the other pane | F5 or F6 |
| Create a folder | F7 |
| Move to Trash | ⌘⌫ |

You can also drag between panes. Hold ⌘ to move instead of copying. Click the star to save a favourite in both panes. Search looks through subfolders, skips hidden items and leaves symbolic links alone.

## How it works

- [PanelView](Sources/PanelView.swift) handles navigation, selection and search in one pane. [MainWindowController](Sources/MainWindowController.swift) coordinates operations between them.
- [FileModel](Sources/FileModel.swift) lists folders and finds matches. [FileOperations](Sources/FileOperations.swift) handles name conflicts and checks whether a destination is inside the folder being copied or moved.
- [Persistence](Sources/Persistence.swift) saves favourites, view modes and the last two folder paths in macOS user defaults.

## Contributing

Small fixes are welcome. If a keyboard shortcut behaves differently in grid and list view, tell me which view you used and what you expected. Run `./build/run-tests "$PWD/TestFiles/Automated"` after building. See [Contributing](CONTRIBUTING.md) for a manual check and [Security](SECURITY.md) for private reports.

## Credits and license

DualPane by Jimmy Granlund ([Quirkado](https://github.com/quirkado)). The [MIT License](LICENSE) covers the app, tests, documentation and supporting code. See [Assets](ASSETS.md) for the icon, screenshot and soundtrack.
