# Contributing to DualPane

A small fix can go straight into a pull request. For a larger change, an issue is a good place to talk through the behaviour first. Please write issues and pull requests in English.

For a bug report, include your macOS version, the view in each pane, which pane was active and the steps you took. Replace real filenames and paths with examples. For sensitive reports, follow [Security](SECURITY.md).

## Check a change

From the repository root on macOS, run

```sh
./build.sh
./build/run-tests "$PWD/TestFiles/Automated"
```

Each run creates a fresh folder under `TestFiles/Automated`. Add regression checks for file operations in [tests/main.swift](tests/main.swift).

For interface changes, copy `TestFiles/Samples` to a temporary folder. Open the copied Project and Material folders. Try copying Brief.txt with F5, cancel the conflict prompt and check that both originals remain. Repeat with a new name. Switch panes with Tab and preview the copy with Space. Try dragging it back and check the destination shown before confirming.

Mention what you tested in your pull request. Use English for code, comments and documentation. Add Swedish translations in [Localizable.strings](Resources/sv.lproj/Localizable.strings). Check both languages in the app menu. Please leave signing credentials, generated files and personal screenshots out of commits. Document new assets and their terms in [ASSETS.md](ASSETS.md).
