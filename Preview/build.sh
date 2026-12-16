#!/bin/zsh
set -eu
exec "${0:a:h:h}/build.sh" --preview "${1:?Provide output app path}"
