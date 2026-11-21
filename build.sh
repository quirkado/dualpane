#!/bin/bash
# Bygger DualPane.app (utan Xcode-projekt, utan externa beroenden)
# samt testbinären som delar FileOperations.swift med appen.
set -euo pipefail
cd "$(dirname "$0")"

APP="DualPane.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build

swiftc -O -whole-module-optimization -Xlinker -x -Xlinker -dead_strip Sources/*.swift \
  -o build/DualPane -framework AppKit -framework QuickLookUI
cp Assets/DualPane.icns "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>DualPane</string>
    <key>CFBundleDisplayName</key><string>DualPane</string>
    <key>CFBundleIconFile</key><string>DualPane.icns</string>
    <key>CFBundleIdentifier</key><string>se.jimmy.dubbelkommando</string>
    <key>CFBundleExecutable</key><string>DualPane</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.6</string>
    <key>CFBundleVersion</key><string>8</string>
    <key>NSHumanReadableCopyright</key><string>© Quirkado 2026 – Jimmy Granlund</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
EOF

# Testbinär (delar exakt samma fillogik som appen)
swiftc Sources/FileOperations.swift Sources/FileModel.swift tests/main.swift -o build/run-tests
mv -f build/DualPane "$APP/Contents/MacOS/DualPane"
# Det äldre miljövariabelnamnet fungerar fortfarande för befintliga lokala byggen.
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
