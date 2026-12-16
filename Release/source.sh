#!/bin/zsh
# Snapshot the reviewed Git candidates, preserving executable bits.
set -eu
setopt pipefail
cd "${0:a:h:h}"
./Tests/release-check.sh
base=Steam-Controller-for-Mac-0.0.1
mkdir -p Builds
target="$PWD/Builds/$base-source.zip"
temp=$(mktemp -d "$PWD/Builds/.source.XXXXXXXX")
trap 'rm -rf "$temp"' EXIT
mkdir "$temp/$base"
git ls-files --cached --others --exclude-standard -z | while IFS= read -r -d '' item; do
    [[ -f "$item" && ! -L "$item" ]] || exit 1
    mkdir -p "$temp/$base/${item:h}"
    cp -p "$item" "$temp/$base/$item"
done
(
    cd "$temp"
    /usr/bin/zip -qrX source.zip "$base"
    /usr/bin/unzip -tq source.zip
)
mv "$temp/source.zip" "$target"
shasum -a 256 "$target"
