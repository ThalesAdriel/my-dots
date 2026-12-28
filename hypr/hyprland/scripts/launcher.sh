#!/bin/sh
# Fuzzel with the icons picked in Settings, which it cannot read by itself.
icons=$(sed -n 's/^[[:space:]]*icon_theme = "\([^"]*\)".*/\1/p' "${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprland/theme.lua" 2>/dev/null)
exec fuzzel ${icons:+"--icon-theme=$icons"}
