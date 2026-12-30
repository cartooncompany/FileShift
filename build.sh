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
<key>NSAppleEventsUsageDescription</key><string>Finder에서 선택한 파일을 읽고 Pages, Numbers, Keynote에서 로컬 사본을 내보냅니다.</string>
</dict></plist>
PLIST
mkdir -p "$app/Contents/Resources"
cp hangul.py "$app/Contents/Resources/"
cp offline.py "$app/Contents/Resources/"
swiftc OCR.swift -o "$app/Contents/Resources/ocr"
codesign --force --sign - "$app/Contents/Resources/ocr"
swiftc Engine.swift main.swift -o "$app/Contents/MacOS/FileShift"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
