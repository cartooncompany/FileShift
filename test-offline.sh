set -eu
mkdir -p .build
swiftc OCR.swift -o .build/ocr
"$HOME/Library/Application Support/FileShift/documents/bin/python" -I Tests/offline.py
