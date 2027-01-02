#!/usr/bin/env bash
# Opens files by type: PDF -> PDF reader, code -> Vim family in a terminal,
# .txt and office documents -> LibreOffice, everything else -> xdg-open.
f="$1"
have() { command -v "$1" >/dev/null 2>&1; }
run() { have "$1" && { setsid -f "$@" >/dev/null 2>&1; exit 0; }; }
note() { have notify-send && notify-send "Open file" "$1"; echo "$1" >&2; }

edit() {
  local ed= t
  for t in nvim vim vi; do have "$t" && { ed=$t; break; }; done
  [[ -n "$ed" ]] || { note "Install neovim or vim"; exit 1; }
  for t in "${TERMINAL:-}" kitty foot alacritty ghostty ptyxis konsole gnome-terminal xterm; do
    [[ -n "$t" ]] && have "$t" || continue
    case "${t##*/}" in
      kitty|foot)            run "$t" "$ed" -- "$1" ;;
      ptyxis|gnome-terminal) run "$t" -- "$ed" -- "$1" ;;
      *)                     run "$t" -e "$ed" -- "$1" ;;
    esac
  done
  note "No terminal found. Set \$TERMINAL."; exit 1
}

office() {
  run libreoffice "$1"
  have flatpak && flatpak info org.libreoffice.LibreOffice >/dev/null 2>&1 &&
    run flatpak run org.libreoffice.LibreOffice "$1"
}

if [[ -f "$f" ]]; then
  case "${f,,}" in
    *.pdf)
      for v in papers evince okular zathura; do run "$v" "$f"; done
      note "No PDF reader. Run: sudo dnf install papers"; exit 1 ;;
    *.doc|*.docx|*.odt|*.rtf|*.xls|*.xlsx|*.ods|*.ppt|*.pptx|*.odp)
      office "$f" ;;
    *.txt)
      office "$f"; edit "$f" ;;  # editor only if LibreOffice is missing
    *.svg) ;;  # an image, even though it is text inside
    *.md|*.csv|*.log|*.conf|*.ini|*.toml|*.yaml|*.yml|*.json|*.qml|*.nix|*.sh|*.py|*.rs|*.lua|*.java|*.kt|*.rb|*.php|*.swift|*.zig|*.hs|*.tsx|*.jsx|*.html|*.js|*.ts|*.c|*.h|*.cpp|*.go|*.css|*.xml)
      edit "$f" ;;
    *)
      case "$(file -bL --mime-type -- "$f" 2>/dev/null)" in
        text/*|inode/x-empty|application/json) edit "$f" ;;
      esac ;;
  esac
fi
exec setsid -f xdg-open "$f" >/dev/null 2>&1
