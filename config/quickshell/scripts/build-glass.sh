#!/usr/bin/env bash
# Compiles the glass shader once (again only if the source changed).
d="$(cd "$(dirname "$0")/../assets/shaders" && pwd)"
[[ -f "$d/glass.frag.qsb" && ! "$d/glass.frag" -nt "$d/glass.frag.qsb" ]] && exit 0
for q in /usr/lib64/qt6/bin/qsb /usr/lib/qt6/bin/qsb "$(command -v qsb-qt6)" "$(command -v qsb)"; do
  [[ -n "$q" && -x "$q" ]] && exec "$q" --qt6 -o "$d/glass.frag.qsb" "$d/glass.frag"
done
echo "qsb not found" >&2
exit 127
