#!/usr/bin/env bash
# Copies your own scripts from ~/.local/bin into the repo. Only this folder, nothing else in ~/.local.
set -euo pipefail
dest="$(cd "$(dirname "$0")" && pwd)/local/bin"
mkdir -p "$dest"
shopt -s nullglob dotglob
for f in "$HOME"/.local/bin/*; do
  case "${f##*/}" in qs|quickshell) continue ;; esac   # the installer builds these itself
  [[ -f $f ]] || continue                              # skips folders and broken links
  cp -L -- "$f" "$dest/"
  echo "added ${f##*/}"
done
echo "Look through $dest for passwords or tokens before you commit."
