#!/bin/bash
# Runs the real installer, sudo and all, as a normal user. It replaces the login screen, so only in a container.
set -euo pipefail
[ "${CI:-}" = true ] || { echo "this changes /etc/greetd; run it in a throwaway container with CI=true"; exit 1; }

repo=$(cd "$(dirname "$0")/.." && pwd)
export XDG_CONFIG_HOME="$HOME/.config"
XDG_RUNTIME_DIR=$(mktemp -d)
export XDG_RUNTIME_DIR

is() {
    [ "$2" = "$3" ] || { printf 'FAIL  %s\n  expected: %s\n  got:      %s\n' "$1" "$2" "$3"; exit 1; }
    echo "ok    $1"
}

command_line() {
    sed -n 's/^command = //p' /etc/greetd/config.toml
}

greeter_command() {
    echo "\"env QUICKGREET_KB_LAYOUT=$1 QUICKGREET_KB_VARIANT=$2 Hyprland --config /usr/share/quickgreet/hyprland.lua\""
}

config_ok() {
    local out
    out=$(Hyprland --verify-config --config "$1" 2>&1) || true
    is "Hyprland accepts $1" "config ok" "$(tail -n 1 <<<"$out" | grep -x 'config ok' || echo "$out")"
}

mkdir -p "$XDG_CONFIG_HOME/mpv"
echo mine >"$XDG_CONFIG_HOME/mpv/input.conf"
echo old >"$XDG_CONFIG_HOME/starship.toml"

echo KEYMAP=de-latin1-nodeadkeys | sudo tee /etc/vconsole.conf >/dev/null

echo "== --config"
echo y | "$repo/install.sh" --config
is "personal file kept" mine "$(cat "$XDG_CONFIG_HOME/mpv/input.conf")"
is "replaced file is in the backup" old "$(cat "$HOME"/.config_backup_*/starship.toml)"
is "greeter keyboard is the one of the system" "$(greeter_command de nodeadkeys)" "$(command_line)"
is "greeter files belong to root" "root:root 755" "$(stat -c '%U:%G %a' /usr/share/quickgreet/quickgreet)"
is "greeter launcher" /usr/share/quickgreet/quickgreet "$(readlink /usr/local/bin/quickgreet)"
is "greeter cache is private" "greeter 700" "$(stat -c '%U %a' /var/cache/quickgreet)"
is "greetd is enabled" enabled "$(systemctl is-enabled greetd.service)"
is "screenshot.sh is executable" 755 "$(stat -c %a "$XDG_CONFIG_HOME/hypr/hyprland/scripts/screenshot.sh")"
config_ok "$XDG_CONFIG_HOME/hypr/hyprland.lua"
config_ok /usr/share/quickgreet/hyprland.lua

echo "== --update"
cat >"$XDG_CONFIG_HOME/hypr/hyprland/input.lua" <<'LUA'
-- qsbar-input: {"kb_layout":"us","kb_variant":"intl","invert_brightness_keys":true}
hl.config({
	input = {
		kb_layout = "us",
		kb_variant = "intl",
	},
})
LUA
before=$(sha256sum "$XDG_CONFIG_HOME/hypr/hyprland/input.lua")
"$repo/install.sh" --update
is "input.lua kept" "$before" "$(sha256sum "$XDG_CONFIG_HOME/hypr/hyprland/input.lua")"
is "greeter keyboard comes from input.lua" "$(greeter_command us intl)" "$(command_line)"
is "greeter can read the layout qsbar saves" "$(printf 'layout=us\nvariant=intl')" "$(sudo -u greeter cat /var/lib/quickgreet/keyboard)"
is "qsbar can write it without sudo" yes "$([ -w /var/lib/quickgreet/keyboard ] && echo yes)"
config_ok "$XDG_CONFIG_HOME/hypr/hyprland.lua"

echo "== user.lua"
user=$XDG_CONFIG_HOME/hypr/hyprland/user.lua
cp "$user" "$XDG_RUNTIME_DIR/user.lua"
# Every example in it, as if I had taken the comment off all of them.
sed -i 's/^-- \(hl\..*\)/\1/' "$user"
is "its examples are there" yes "$([ "$(grep -c '^hl\.' "$user")" -gt 4 ] && echo yes)"
config_ok "$XDG_CONFIG_HOME/hypr/hyprland.lua"
echo 'hl.config({ general = { not_an_option = 1 } })' >"$user"
is "it is read" 1 "$(Hyprland --verify-config --config "$XDG_CONFIG_HOME/hypr/hyprland.lua" 2>&1 | grep -c not_an_option)"
rm "$user"
config_ok "$XDG_CONFIG_HOME/hypr/hyprland.lua"
cp "$XDG_RUNTIME_DIR/user.lua" "$user"

echo "== --check"
check=$("$repo/install.sh" --check) && code=0 || code=$?
echo "$check"
is "only the packages this container does not have are wrong" "1 FAIL desktop" "$code $(awk '$1 == "FAIL" { print $1, $2 }' <<<"$check")"
is "login screen checked" "ok    login screen, keyboard us intl" "$(grep 'login screen' <<<"$check")"
printf 'layout=br\nvariant=\n' >/var/lib/quickgreet/keyboard
is "different keyboards are noticed" 1 "$("$repo/install.sh" --check | grep -c 'FAIL  the login screen and the desktop use different keyboards')"
printf 'layout=us\nvariant=intl\n' >/var/lib/quickgreet/keyboard

echo "== --theme"
# Enter keeps red and the alternative icons, then pacman asks before it installs gtk-update-icon-cache.
"$repo/install.sh" --theme <<<$'\n\ny'
icons="$HOME/.local/share/icons"
is "icon theme installed" "Name=WhiteSur-red-dark" "$(grep '^Name=' "$icons/WhiteSur-red-dark/index.theme")"
is "folder icon is there" yes "$([ -s "$icons/WhiteSur-red-dark/places/scalable/folder.svg" ] && echo yes)"
is "file manager icon is the alternative one" 5c681c6744e8b15c214a3df839a4d370fcece179106aad76264fcbc25e98373c \
    "$(sha256sum "$icons/WhiteSur-red-dark/apps/scalable/file-manager.svg" | cut -d' ' -f1)"
is "no broken links in the theme" "" "$(find "$icons/WhiteSur-red-dark" -maxdepth 2 -xtype l)"
is "theme.lua uses it" 1 "$(grep -c 'icon_theme = "WhiteSur-red-dark"' "$XDG_CONFIG_HOME/hypr/hyprland/theme.lua")"
config_ok "$XDG_CONFIG_HOME/hypr/hyprland.lua"

red=$(sha256sum "$icons/WhiteSur-red-dark/places/scalable/folder.svg" | cut -d' ' -f1)
seen=$red
# The one without a name of its own, and one of the others.
for color in blue purple; do
    "$repo/install.sh" --theme "$color"
    name=$(sed -n 's/.*icon_theme = "\(.*\)".*/\1/p' "$XDG_CONFIG_HOME/hypr/hyprland/theme.lua")
    is "$color icons installed" "Name=$name" "$(grep '^Name=' "$icons/$name/index.theme")"
    folder=$(sha256sum "$icons/$name/places/scalable/folder.svg" | cut -d' ' -f1)
    is "$color folders are not the ones before" no "$(grep -q "$folder" <<<"$seen" && echo yes || echo no)"
    seen="$seen $folder"
done

echo "== another login screen"
printf '[Service]\nExecStart=/bin/true\n[Install]\nAlias=display-manager.service\n' | sudo tee /usr/lib/systemd/system/lightdm.service >/dev/null
printf '[Service]\nExecStart=/bin/true\n[Install]\nWantedBy=multi-user.target\n' | sudo tee /usr/lib/systemd/system/ly@.service >/dev/null
sudo systemctl disable greetd.service
sudo systemctl enable lightdm.service
"$repo/install.sh" --update
is "--update leaves it alone" "enabled disabled" "$(systemctl is-enabled lightdm.service greetd.service | xargs)"
is "--check says which one it is" 1 "$("$repo/install.sh" --check | grep -c 'warn  the login screen in use is lightdm')"
"$repo/install.sh" --greeter <<<y
is "--greeter takes its place" "disabled enabled" "$(systemctl is-enabled lightdm.service greetd.service | xargs)"
sudo systemctl enable ly@tty2.service
"$repo/install.sh" --greeter <<<y
is "ly does not open next to it" "disabled enabled" "$(systemctl is-enabled ly@tty2.service greetd.service | xargs)"

echo "== the check above can fail"
echo 'hl.config({ general = { not_an_option = 1 } })' >"$XDG_RUNTIME_DIR/bad.lua"
out=$(Hyprland --verify-config --config "$XDG_RUNTIME_DIR/bad.lua" 2>&1) || true
if grep -qx 'config ok' <<<"$out"; then
    echo "FAIL  Hyprland accepted a broken config"
    exit 1
fi
echo "ok    a broken config is refused"
