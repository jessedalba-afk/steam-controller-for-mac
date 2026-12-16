#!/bin/zsh
# Use the exact same SDK for the bundled framework and release signing tools.
# For an offline build, set SPARKLE_DIR to the folder containing the original
# Sparkle-2.11.0.tar.xz asset (or that same file named release.tar.xz).
set -eu
destination=${1:?Provide a fresh extraction directory}
mkdir "$destination"
asset=Sparkle-2.11.0.tar.xz
expected=34940e60a4f8a0b1c3bcbb8a6ecc15a0708b55d0b667e9a3bfc732df354bb89e
if [[ -n "${SPARKLE_DIR:-}" ]]; then
    archive="$SPARKLE_DIR/$asset"
    if [[ ! -f "$archive" ]]; then archive="$SPARKLE_DIR/release.tar.xz"; fi
    [[ -f "$archive" ]] || { print -u2 "Missing $asset in SPARKLE_DIR"; exit 1; }
    cp "$archive" "$destination/$asset"
else
    /usr/bin/curl --proto '=https' --proto-redir '=https' --fail --location --silent --show-error \
        --retry 2 "https://github.com/sparkle-project/Sparkle/releases/download/2.11.0/$asset" \
        --output "$destination/$asset"
fi
cd "$destination"
print -r -- "$expected  $asset" | /usr/bin/shasum -a 256 -c -
/usr/bin/tar -xf "$asset" ./Sparkle.framework ./LICENSE ./bin
/usr/bin/codesign --verify --deep --strict Sparkle.framework
