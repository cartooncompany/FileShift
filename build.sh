set -eu
app=.build/FileShift.app
mkdir -p "$app/Contents/MacOS"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>FileShift</string>
<key>CFBundleName</key><string>FileShift</string>
<key>CFBundleIdentifier</key><string>com.cartooncompany.FileShift</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSUIElement</key><true/>
<key>NSAppleEventsUsageDescription</key><string>선택한 파일의 경로를 Finder에서 가져옵니다.</string>
</dict></plist>
PLIST
mkdir -p "$app/Contents/Resources"
cp hangul.py "$app/Contents/Resources/"
swiftc Engine.swift main.swift -o "$app/Contents/MacOS/FileShift"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
