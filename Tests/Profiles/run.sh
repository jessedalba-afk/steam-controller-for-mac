#!/bin/zsh
set -eu
cd "${0:a:h:h:h}"
tempDir=$(mktemp -d)
trap 'rm -f "$tempDir/check"; rmdir "$tempDir"' EXIT
swiftc -import-objc-header Controller.h PadBridge.swift Input.swift Bindings.swift \
    FocusNavigation.swift DockNavigation.swift TextFieldClick.swift PadGesture.swift Shake.swift Feedback.swift Shortcuts.swift Capture.swift Profiles.swift SetupWizard.swift Updates.swift Orbit.swift \
    Theme.swift GameCapture.swift GameOutput.swift SteamLayouts.swift Sessions.swift ControlsEditor.swift Views.swift Tests/Profiles/main.swift -o "$tempDir/check"
"$tempDir/check"
