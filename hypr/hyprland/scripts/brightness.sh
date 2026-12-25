#!/bin/sh
. "${0%/*}/lib/notify.sh"

apply() {
	state=$(brightnessctl -m set "$1")
	[ -n "$state" ] || exit 1

	percent=${state#*,*,*,}
	percent=${percent%%,*}
	percent=${percent%\%}

	notify_replacing brightness -h int:value:"$percent" -i display-brightness "Brightness: $percent%"
}

# Some laptops report the two keys swapped; Settings -> Keyboard saves that in input.lua.
keys_inverted() {
	grep -q '^-- qsbar-input:.*"invert_brightness_keys":true' \
		"${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprland/input.lua" 2>/dev/null
}

action=${1-}
case "$action" in
--key-up) if keys_inverted; then action=--dec; else action=--inc; fi ;;
--key-down) if keys_inverted; then action=--inc; else action=--dec; fi ;;
esac

case "$action" in
--inc) apply 10%+ ;;
--dec) apply 10%- ;;
esac
