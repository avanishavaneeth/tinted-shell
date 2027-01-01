#!/usr/bin/env bash
# Copies your own scripts (~/.local/bin) and wallpapers (~/Pictures/wallpapers) into the repo.
set -euo pipefail
repo="$(cd "$(dirname "$0")" && pwd)"
shopt -s nullglob dotglob

gather() {   # gather <from> <to>
  local f n=0
  mkdir -p "$2"
  for f in "$1"/*; do
    case "${f##*/}" in qs|quickshell|tldr|shtab|wsdump) continue ;; esac     # the installer installs these
    [[ -f $f ]] || continue
    if (( $(stat -Lc %s "$f") > 50000000 )); then echo "skipped (over 50 MB): ${f##*/}"; continue; fi
    cp -L -- "$f" "$2/"; n=$((n + 1))
  done
  echo "$n files from $1"
}
gather "$HOME/.local/bin" "$repo/local/bin"
gather "$HOME/Pictures/wallpapers" "$repo/wallpapers"
du -sh "$repo/wallpapers"
echo "Check local/bin for passwords or tokens before you commit."
