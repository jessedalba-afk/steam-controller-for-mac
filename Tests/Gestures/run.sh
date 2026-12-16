#!/bin/zsh
set -eu
cd "${0:a:h:h:h}"
tempDir=$(mktemp -d)
trap 'rm -f "$tempDir/check"; rmdir "$tempDir"' EXIT
swiftc Input.swift PadGesture.swift FocusNavigation.swift DockNavigation.swift Tests/Gestures/main.swift -o "$tempDir/check"
"$tempDir/check"
