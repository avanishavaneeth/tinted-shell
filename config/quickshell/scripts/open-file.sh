#!/usr/bin/env bash
# Opens documents in real desktop apps instead of the web browser.
f="$1"
run() { command -v "$1" >/dev/null 2>&1 && { setsid -f "$@" >/dev/null 2>&1; exit 0; }; }
office() {
  run libreoffice "$@"
  command -v flatpak >/dev/null && flatpak info org.libreoffice.LibreOffice >/dev/null 2>&1 &&
    { setsid -f flatpak run org.libreoffice.LibreOffice "$@" >/dev/null 2>&1; exit 0; }
}
if [[ -f "$f" ]]; then
  case "${f,,}" in
    *.pdf) for v in papers evince okular zathura; do run "$v" "$f"; done; office --draw "$f" ;;
    *.doc|*.docx|*.odt|*.rtf|*.txt|*.xls|*.xlsx|*.ods|*.csv|*.ppt|*.pptx|*.odp) office "$f" ;;
  esac
fi
exec setsid -f xdg-open "$f" >/dev/null 2>&1
