set -eu
mkdir -p .build
swiftc -D SMOKE Engine.swift main.swift Tests/Smoke.swift -o .build/smoke
.build/smoke
