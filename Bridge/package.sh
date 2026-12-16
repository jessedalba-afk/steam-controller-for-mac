#!/bin/zsh
# Build the installer for the exact app binary that will be installed.
set -eu
app=${1:?Provide the signed app path}
sdk=${2:?Provide Karabiner-DriverKit-VirtualHIDDevice v9.0.0 source directory}
out=${3:?Provide an output directory}
app=${app:a}
sdk=${sdk:a}
out=${out:a}
cd "${0:a:h}"
mkdir -p "$out"
driver="$sdk/dist/Karabiner-DriverKit-VirtualHIDDevice-9.0.0.pkg"
[[ "$(shasum -a 256 "$driver" | cut -d ' ' -f1)" == 854caad5ccd5bbcd06614bb7421b2202f328816cc3a14cb0a7fbb80c680fcc24 ]]
pkgutil --check-signature "$driver" | grep -F 'Developer ID Installer: Fumihiko Takayama (G43BCU2T37)'
codesign --verify --strict "$app"
hash=$(codesign -dv --verbose=4 "$app" 2>&1 | sed -n 's/^CDHash=//p')
[[ ${#hash} == 40 ]]
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
root="$work/root/Library"
dst="$root/PrivilegedHelperTools"
mkdir -p "$dst" "$root/LaunchDaemons"
headers="$sdk/vendor/vendor/include"
clang -fno-objc-arc -I "$headers" -c "$sdk/vendor/vendor/src/pqrs/osx/autorelease_pool/PQRSOSXAutoreleasePoolImpl.m" -o "$work/pool.o"
clang++ -std=c++23 -O2 -Wall -DCLIENT_HASH="\"$hash\"" -DCLIENT_UID=$(id -u) -isystem "$headers" -isystem "$sdk/include" Home.cpp "$work/pool.o" -framework Security -framework Foundation -framework IOKit -o "$dst/local.dalba.steamcontroller.home"
codesign --force -s - "$dst/local.dalba.steamcontroller.home"
for name in driver home; do
    job=local.dalba.steamcontroller.$name
    plist="$root/LaunchDaemons/$job.plist"
    if [[ "$name" == driver ]];then
        program="/Library/Application Support/org.pqrs/Karabiner-DriverKit-VirtualHIDDevice/Applications/Karabiner-VirtualHIDDevice-Daemon.app/Contents/MacOS/Karabiner-VirtualHIDDevice-Daemon"
        extra='<key>KeepAlive</key><true/>'
    else
        program="/Library/PrivilegedHelperTools/$job"
        extra='<key>Sockets</key><dict><key>Control</key><dict><key>SockPathName</key><string>/var/run/steamcontroller-home.sock</string><key>SockPathMode</key><integer>438</integer></dict></dict>'
    fi
    cat > "$plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>Label</key><string>$job</string>
<key>ProgramArguments</key><array><string>$program</string></array>
<key>ThrottleInterval</key><integer>10</integer>
$extra
</dict></plist>
EOF
    plutil -lint "$plist"
done
pkgbuild --root "$work/root" --ownership recommended --scripts scripts --identifier local.dalba.steamcontroller.bridge --version 3.11 "$work/bridge.pkg"
if [[ "${4:-full}" == "helper-only" ]]; then
    pkgutil --pkg-info org.pqrs.Karabiner-DriverKit-VirtualHIDDevice | grep -F 'version: 9.0.0'
    productbuild --package "$work/bridge.pkg" "$out/Steam Controller Helper 3.pkg"
else
    productbuild --package "$driver" --package "$work/bridge.pkg" "$out/Steam Controller iPad Support.pkg"
fi
echo "Client $hash • $(id -u)"
