#!/bin/zsh
# Inspect the working tree that would be shared in a source release.
set -eu
setopt pipefail
export LC_ALL=C GIT_OPTIONAL_LOCKS=0
cd "${0:a:h:h}"

if (( $# > 1 )) || [[ ${1:-} != "" && $1 != --list ]]; then
    print -u2 'Usage: ./Tests/release-check.sh [--list]'
    exit 2
fi
[[ $(git rev-parse --show-toplevel) == "$PWD" ]] || {
    print -u2 'Run this check inside the controller repository.'
    exit 2
}

integer count=0 issues=0
flag() {
    print -ru2 -- "Review ${(q)1} — $2"
    (( ++issues ))
}

for item in .gitignore README.md SECURITY.md CONTRIBUTING.md Controller.h build.sh \
            {Bindings,ControlsEditor,DockNavigation,Feedback,FocusNavigation,Icon,Input,KeyboardPlacement,Menu,Orbit,PadGesture}.swift \
            {PadBridge,GameCapture,GameOutput,SteamLayouts,Sessions,Shake,Capture,Shortcuts,Profiles,SetupWizard,Updates,TextFieldClick,Theme,Views,main}.swift \
            Release/{Artwork.swift,dmg.py,source.sh,feed.sh,sparkle.sh,installer.sh} docs/Setup.md .github/FUNDING.yml \
            docs/{desktop,controls,keyboard,ipad,setup}.png Preview/{build.sh,main.swift} \
            Tests/{run.sh,main.swift,release-check.sh} \
            Tests/{Focus,Fields,Dock,Placement,Gestures,Profiles,Capture}/{run.sh,main.swift} \
            Bridge/{Home.cpp,package.sh,remove.sh,scripts/postinstall}; do
    if [[ ! -f $item ]] || git check-ignore --no-index -q -- "$item"; then
        flag "$item" 'required file missing or ignored'
    fi
done

# Catch personal machine paths and recognizable secret formats. Never print
# the matched content. Read both tracked and eligible untracked file names
# with NUL delimiters so that spaces and line breaks cannot split a name.
private='(/Users|/home)/[[:alnum:]_.-]+/|/private/var/[f]olders/|[c]odex-remote-attachments/'
private+='|-----BEGIN ([A-Z0-9 ]+ )?PRIVATE KEY-----|gh[pousr]_[[:alnum:]]{30,}|github_pat_[[:alnum:]_]{30,}'
private+='|(AKIA|ASIA)[0-9A-Z]{16}|sk-(proj-)?[A-Za-z0-9_-]{32,}'

git ls-files -z --cached --others --exclude-standard | while IFS= read -r -d '' item; do
    (( ++count ))
    if [[ ${1:-} == --list ]]; then
        print -r -- "${(q)item}"
    fi
    if [[ -L $item || ! -f $item ]]; then
        flag "$item" 'missing file, link or directory'
        continue
    fi
    if git check-ignore --no-index -q -- "$item"; then
        flag "$item" 'tracked despite an ignore rule'
        continue
    fi
    case "$item" in
        docs/*.png|docs/*.jpg|docs/*.jpeg|docs/*.webp)
            case $(file -b -- "$item") in
                PNG*|JPEG*|*Web/P*) ;;
                *) flag "$item" 'unrecognized image' ;;
            esac
            continue
            ;;
        *.sh|Bridge/scripts/postinstall)
            [[ -x $item ]] || flag "$item" 'missing execute permission'
            case $(head -n 1 -- "$item") in
                '#!/bin/zsh') /bin/zsh -n "$item" || flag "$item" 'invalid zsh syntax' ;;
                '#!/bin/sh') /bin/sh -n "$item" || flag "$item" 'invalid sh syntax' ;;
                '#!/bin/bash') /bin/bash -n "$item" || flag "$item" 'invalid bash syntax' ;;
                *) flag "$item" 'unrecognized shell interpreter' ;;
            esac
            ;;
        *.swift|*.h|*.cpp|Release/dmg.py|*.md|.gitignore|LICENSE|LICENSE.*|.github/FUNDING.yml|.github/workflows/*.yml|.github/workflows/*.yaml) ;;
        *) flag "$item" 'unexpected release file type' ;;
    esac
    if [[ -s $item ]] && ! grep -Iq . -- "$item"; then
        flag "$item" 'unreadable or binary file'
    elif grep -Eq "$private" -- "$item"; then
        flag "$item" 'possible private path or credential'
    elif (( $? > 1 )); then
        flag "$item" 'scan failed'
    fi
done

if (( issues )); then
    print -u2 -- "$issues issue(s) in $count candidate files."
    exit 1
fi
print -- "Checked $count candidate files. Review documentation images and the final diff before publishing."
