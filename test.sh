set -eu
mkdir -p .build
swiftc Engine.swift Tests/main.swift -o .build/tests
.build/tests
