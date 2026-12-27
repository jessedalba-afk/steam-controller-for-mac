#!/bin/zsh
set -eu
if [[ -n "${SPARKLE_DIR:-}" ]]; then export SPARKLE_DIR=${SPARKLE_DIR:a}; fi

# Resolve paths before changing directories so callers can use a relative path.
case "${1:-}" in
    --preview)
        target=${2:?Provide output app path}
        name="Steam Controller iPad Preview"
        bundleID=local.dalba.SteamControllerMac.iPadPreview
        usage='<key>NSCameraUsageDescription</key><string>Show only the USB-connected iPad screen for controller tuning. Nothing is recorded.</string>'
        ;;
    "")
        name="Steam Controller for Mac"
        target="${ORBIT_DEST:-$HOME/Applications/$name.app}"
        bundleID=local.dalba.SteamControllerMac
        usage='<key>CFBundleIconFile</key><string>Steam Controller for Mac.icns</string>
<key>LSUIElement</key><true/>
<key>NSInputMonitoringUsageDescription</key><string>Read your Steam Controller buttons, sticks and trackpads.</string>
<key>NSCameraUsageDescription</key><string>Save a screenshot or silent recording of your USB-connected iPad display when you press Start and Select together. No webcam or microphone is used.</string>
<key>NSScreenCaptureUsageDescription</key><string>Save screenshots and silent screen recordings when you press Start and Select together.</string>
<key>SUFeedURL</key><string>https://github.com/jessedalba-afk/steam-controller-for-mac/releases/latest/download/appcast.xml</string>
<key>SUPublicEDKey</key><string>B03Xu8KOcOH8Djnqmpu7nLlWXxDh6y3aNp52D2jR2MA=</string>
<key>SUEnableAutomaticChecks</key><false/>
<key>SUAllowsAutomaticUpdates</key><false/>
<key>SUAutomaticallyUpdate</key><false/>
<key>SUVerifyUpdateBeforeExtraction</key><true/>
<key>SURequireSignedFeed</key><true/>
<key>SURequireFeedBundleIdentifier</key><true/>'
        ;;
    *) print -u2 'Usage: [ORBIT_DEST=path] ./build.sh'; exit 2 ;;
esac
target=${target:a}
cd "${0:a:h}"

# Never turn a random directory, symlink or unrelated app into a build target.
checkDestination() {
    local plist="$target/Contents/Info.plist"
    if [[ ! -L "$target" ]]; then
        if [[ ! -e "$target" ]]; then return 0; fi
        if [[ -f "$plist" && -x "$target/Contents/MacOS/$name" ]] &&
           [[ "$(plutil -extract CFBundleIdentifier raw -o - "$plist")" == "$bundleID" ]] &&
           [[ "$(plutil -extract CFBundleExecutable raw -o - "$plist")" == "$name" ]]; then
            return 0
        fi
    fi
    print -u2 "Refusing to replace an unrelated destination: $target"
    exit 1
}

checkDestination
mkdir -p "${target:h}"
tmp=$(mktemp -d "${target:h}/.steam-controller.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
app="$tmp/$name.app"
mkdir -p "$app/Contents/MacOS"

if [[ ${1:-} == --preview ]]; then
    swiftc -target "$(uname -m)-apple-macos14.0" -suppress-warnings Preview/main.swift -o "$app/Contents/MacOS/$name"
else
    mkdir -p "$app/Contents/Resources" "$app/Contents/Frameworks" "$tmp/$name.iconset"
    ./Release/sparkle.sh "$tmp/sdk"
    mv "$tmp/sdk/Sparkle.framework" "$app/Contents/Frameworks/"
    cp "$tmp/sdk/LICENSE" "$app/Contents/Resources/Sparkle-LICENSE.txt"
    # Optional SDL game client for comparing physical controllers. Keep the
    # desktop app independent from SDL if the SDK isn't installed.
    sdl="${ORBIT_SDL_PREFIX:-/opt/homebrew/opt/sdl3}"
    if [[ -f "$sdl/lib/libSDL3.0.dylib" && -f "$sdl/LICENSE.txt" ]]; then
        dylib="$app/Contents/Frameworks/libSDL3.0.dylib"
        cp "$sdl/lib/libSDL3.0.dylib" "$dylib"
        chmod u+w "$dylib"
        install_name_tool -id '@rpath/libSDL3.0.dylib' "$dylib"
        codesign --force --sign - "$dylib"
        cp "$sdl/LICENSE.txt" "$app/Contents/Resources/SDL3-LICENSE.txt"
    fi
    cp docs/Setup.md "$app/Contents/Resources/Setup.md"
    swift Icon.swift "$tmp/$name.iconset"
    cp "$tmp/Trackpads.png" "$app/Contents/Resources/Trackpads.png"
    cp "$tmp/ControllerMark.png" "$app/Contents/Resources/ControllerMark.png"
    iconutil -c icns "$tmp/$name.iconset" -o "$app/Contents/Resources/$name.icns"
    swiftc -O -target "$(uname -m)-apple-macos14.0" -import-objc-header Controller.h \
        -F "$app/Contents/Frameworks" -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
        PadBridge.swift Input.swift Bindings.swift FocusNavigation.swift DockNavigation.swift TextFieldClick.swift \
        KeyboardPlacement.swift PadGesture.swift Shake.swift Feedback.swift Orbit.swift Theme.swift GameCapture.swift GameOutput.swift SteamLayouts.swift Sessions.swift \
        ControlsEditor.swift Profiles.swift Shortcuts.swift Capture.swift Updates.swift SetupWizard.swift \
        Views.swift Menu.swift main.swift -o "$app/Contents/MacOS/$name"
fi
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>$name</string>
<key>CFBundleDisplayName</key><string>$name</string>
<key>CFBundleName</key><string>$name</string>
<key>CFBundleIdentifier</key><string>$bundleID</string>
<key>NSHumanReadableCopyright</key><string>Made by Jesse Dalba</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>42</string>
<key>CFBundleShortVersionString</key><string>0.0.2</string>
$usage
</dict></plist>
PLIST
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"

# Both directories are on the same volume. An atomic exchange leaves the
# original intact on failure and moves it into our temporary folder on success.
checkDestination
operation=create
if [[ -e "$target" ]]; then operation=swap; fi
swift - "$app" "$target" "$operation" <<'SWIFT'
import Darwin
let args = CommandLine.arguments
let flags = args[3] == "swap" ? RENAME_SWAP : RENAME_EXCL
if renamex_np(args[1], args[2], UInt32(flags)) != 0 {
    perror("Could not install the verified app")
    exit(1)
}
SWIFT
