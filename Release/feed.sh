#!/bin/zsh
# Stage a single signed release locally. Nothing is uploaded.
# Usage: ./Release/feed.sh Builds/Steam-Controller-for-Mac-0.0.1.dmg v0.0.1
set -eu
setopt pipefail
if (( $# < 2 || $# > 3 )); then
    print -u2 'Usage: ./Release/feed.sh app.dmg v0.0.1 [output/appcast.xml]'
    exit 2
fi
image=${1:a}
tag=$2
output=${3:-${image:h}/appcast.xml}
output=${output:a}
account=local.dalba.SteamControllerMac
if [[ ! -f "$image" || -L "$image" || ! "${image:t}" =~ '^[A-Za-z0-9][A-Za-z0-9._-]*\.dmg$' ||
      ! "$tag" =~ '^v?[0-9]+\.[0-9]+\.[0-9]+$' ]]; then
    print -u2 'Provide the app DMG with a URL-safe filename and its release tag.'
    exit 2
fi
if [[ "${output:t}" != appcast.xml || ! -d "${output:h}" || -e "$output" || -L "$output" ]]; then
    print -u2 'Choose a fresh appcast.xml path in an existing directory.'
    exit 2
fi

work=$(mktemp -d "${output:h}/.feed.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
"${0:a:h}/sparkle.sh" "$work/sdk"
tools="$work/sdk/bin"
stage="$work/release"
mkdir "$stage"
cp "$image" "$stage/${image:t}"
/usr/bin/hdiutil verify "$stage/${image:t}"
cat > "$stage/${image:t:r}.html" <<'HTML'
<p>Back up your controller profiles before updating. If you use Universal Control, install the matching iPad helper after updating and check both input permissions.</p>
HTML
prefix="https://github.com/jessedalba-afk/steam-controller-for-mac/releases/download/$tag/"
"$tools/generate_appcast" --account "$account" --maximum-deltas 0 --embed-release-notes \
    --download-url-prefix "$prefix" "$stage"
feed="$stage/appcast.xml"
readFeed() {
    /usr/bin/xmllint --nonet --xpath "string($1)" "$feed"
}
if [[ "$(readFeed '/rss/channel/*[local-name()="bundleIdentifier"]')" != "$account" ||
      "$(readFeed '/rss/channel/item/*[local-name()="shortVersionString"]')" != "${tag#v}" ||
      "$(readFeed '/rss/channel/item/enclosure/@url')" != "$prefix${image:t}" ]]; then
    print -u2 'Appcast identity, version or asset URL does not match the selected release.'
    exit 1
fi
signature=$(readFeed '/rss/channel/item/enclosure/@*[local-name()="edSignature"]')
[[ -n "$signature" ]]
"$tools/sign_update" --verify --account "$account" "$feed"
"$tools/sign_update" --verify --account "$account" "$image" "$signature"
ln "$feed" "$output"
print -r -- "Verified signed feed: $output"
print -r -- "Required DMG asset: $prefix${image:t}"
