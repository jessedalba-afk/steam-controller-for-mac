#!/bin/zsh
# Install only the desktop app in the current user's Applications folder.
set -eu
setopt pipefail
app=${1:a}
target=${2:a}
id=local.dalba.SteamControllerMac
[[ "${app:t}" == 'Steam Controller for Mac.app' && -d "$app" && ! -L "$app" ]]
[[ "$target" == *.pkg && ! -e "$target" && ! -L "$target" && -d "${target:h}" ]]
plist="$app/Contents/Info.plist"
[[ "$(plutil -extract CFBundleIdentifier raw -o - "$plist")" == "$id" ]]
version=$(plutil -extract CFBundleShortVersionString raw -o - "$plist")
codesign --verify --deep --strict "$app"
tmp=$(mktemp -d "${target:h}/.installer.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
mkdir -p root/Applications
ditto "$app" "root/Applications/${app:t}"
pkgbuild --analyze --root root components.plist
# Package the framework as part of the main bundle. Never relocate another
# copy of the app or a Sparkle subcomponent elsewhere on this Mac.
plutil -convert xml1 components.plist
[[ "$(plutil -extract 0.RootRelativeBundlePath raw -o - components.plist)" == "Applications/${app:t}" ]]
plutil -replace 0.BundleIsRelocatable -bool NO components.plist
plutil -replace 0.BundleOverwriteAction -string upgrade components.plist
if plutil -extract 0.ChildBundles xml1 -o /dev/null components.plist 2>/dev/null; then
    plutil -remove 0.ChildBundles components.plist
fi
pkgbuild --root root --install-location / --component-plist components.plist \
    --identifier "$id.desktop" --version "$version" Controller.pkg
productbuild --synthesize --package Controller.pkg Distribution.xml
sed -i '' '/<installer-gui-script/a\
    <title>Steam Controller for Mac</title>\
    <domains enable_anywhere="false" enable_currentUserHome="true" enable_localSystem="false"/>\
    <allowed-os-versions><os-version min="14.0"/></allowed-os-versions>
' Distribution.xml
productbuild --distribution Distribution.xml --package-path . Installer.pkg
pkgutil --expand-full Installer.pkg expanded
installed="expanded/Controller.pkg/Payload/Applications/${app:t}"
codesign --verify --deep --strict "$installed"
diff --no-dereference -qr "$installed" "$app"
grep -q 'enable_currentUserHome="true"' expanded/Distribution
mv Installer.pkg "$target"
shasum -a 256 "$target"
