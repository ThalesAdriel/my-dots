#!/bin/bash
set -euo pipefail

mode="${1:-region}"
shots="$HOME/Pictures/Screenshots"
scripts="$HOME/.config/hypr/hyprland/scripts"
mkdir -p "$shots"

stamp="$(date '+%Y-%m-%d_%H.%M.%S').png"

case "$mode" in
  region)
    file="$shots/$stamp"
    hyprshot -s -m region --freeze --filename "$stamp" --output-folder "$shots" || true
    ;;
  region-edit)
    file="$shots/$stamp"
    hyprshot -s -m region --freeze --filename "$stamp" --output-folder "$shots" -- "$scripts/screenshot_edit.sh" || true
    exit 0
    ;;
  output)
    file="$shots/$stamp"
    hyprshot -s -m output --freeze --filename "$stamp" --output-folder "$shots" || true
    ;;
  all)
    file="$shots/Screenshot_$stamp"
    grim "$file"
    ;;
  *)
    echo "Unknown screenshot mode: $mode" >&2
    exit 1
    ;;
esac

notify_qs() {
  if qs ipc -p "$HOME/.config/qsbar/shell.qml" call screenshot preview "$file" >/dev/null 2>&1; then
    return 0
  fi
  if qs ipc call screenshot preview "$file" >/dev/null 2>&1; then
    return 0
  fi
  local pid
  for pid in $(pgrep -f 'qs.*qsbar|quickshell.*qsbar' 2>/dev/null || true); do
    if qs ipc --pid "$pid" call screenshot preview "$file" >/dev/null 2>&1; then
      return 0
    fi
  done
  return 1
}

if [ -s "$file" ]; then
  if ! notify_qs; then
    notify-send -a "Screenshot" -i "$file" "Screenshot saved" "$(basename "$file")" >/dev/null 2>&1 || true
  fi
fi
