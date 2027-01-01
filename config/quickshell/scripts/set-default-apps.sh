#!/usr/bin/env bash
# Run once: makes file managers and other apps use the same rules as the launcher.
dir="$(cd "$(dirname "$0")" && pwd)"
apps="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
mkdir -p "$apps"
cat > "$apps/tint-open.desktop" <<DESK
[Desktop Entry]
Type=Application
Name=Tint Open
Exec=bash "$dir/open-file.sh" %f
NoDisplay=true
MimeType=text/plain;text/markdown;text/csv;text/x-log;text/x-python;text/x-csrc;text/x-qml;application/x-shellscript;application/json;application/toml;application/yaml;text/x-lua;text/rust;text/x-rust;text/x-go;text/x-java;text/x-c++src;text/x-chdr;
DESK
xdg-mime default tint-open.desktop text/plain text/markdown text/csv text/x-log text/x-python \
  text/x-csrc text/x-qml application/x-shellscript application/json application/toml application/yaml \
  text/x-lua text/rust text/x-rust text/x-go text/x-java text/x-c++src text/x-chdr

for pdf in org.gnome.Papers org.gnome.Evince org.kde.okular org.pwmt.zathura; do
  for d in "$apps" /usr/share/applications /var/lib/flatpak/exports/share/applications; do
    [[ -f "$d/$pdf.desktop" ]] && { xdg-mime default "$pdf.desktop" application/pdf; echo "PDF -> $pdf"; exit 0; }
  done
done
echo "No PDF reader found: sudo dnf install papers, then run this again."
