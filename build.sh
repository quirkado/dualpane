#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

APP="DualPane.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build

swiftc -O -whole-module-optimization -Xlinker -x -Xlinker -dead_strip Sources/*.swift \
  -o build/DualPane -framework AppKit -framework QuickLookUI
mkdir -p "$APP/Contents/Resources/sv.lproj"
plutil -lint Resources/sv.lproj/Localizable.strings
cp Resources/sv.lproj/Localizable.strings "$APP/Contents/Resources/sv.lproj/"
cp Assets/DualPane.icns "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleName</key><string>DualPane</string>
    <key>CFBundleDisplayName</key><string>DualPane</string>
    <key>CFBundleIconFile</key><string>DualPane.icns</string>
    <key>CFBundleIdentifier</key><string>se.jimmy.dubbelkommando</string>
    <key>CFBundleExecutable</key><string>DualPane</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.6.1</string>
    <key>CFBundleVersion</key><string>10</string>
    <key>NSHumanReadableCopyright</key><string>© Quirkado 2026 · Jimmy Granlund</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
EOF

swiftc Sources/Language.swift Sources/FileOperations.swift Sources/FileModel.swift Sources/DirectoryWatcher.swift tests/main.swift -o build/run-tests
mv -f build/DualPane "$APP/Contents/MacOS/DualPane"
identity="${DUALPANE_SIGN_IDENTITY:-${COMMANDER_SIGN_IDENTITY:-}}"
if [[ -z "$identity" && -f build/signing-identity ]]; then
  IFS= read -r identity < build/signing-identity
fi
if [[ -n "$identity" ]]; then
  codesign --force --sign "$identity" --timestamp=none "$APP"
  codesign --verify --strict "$APP"
fi

touch "$APP"
echo "OK: $APP"
