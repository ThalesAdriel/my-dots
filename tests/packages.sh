#!/bin/bash
# Every package and Flatpak install.sh asks for has to exist. Needs a synced pacman with multilib.
set -euo pipefail
cd "$(dirname "$0")/.."

# Only the lists at the top of the installer.
eval "$(sed -n '/^FONTS="/,/^SERVICES="/p' install.sh | sed '$d')"

packages=($FONTS $SHELL_PKGS $APPS $BLUETOOTH_PKGS $BACKLIGHT_PKGS $MULTILIB_PKGS)
[ "${#packages[@]}" -gt 40 ] || { echo "only ${#packages[@]} packages found in install.sh"; exit 1; }

# Resolves the whole install in one transaction, conflicts included, without downloading it.
pacman -Sp --noconfirm --print-format '%n' "${packages[@]}" >/dev/null
echo "ok    ${#packages[@]} packages resolve together"

for app in $FLATPAKS; do
    curl -fsS --retry 5 --retry-all-errors --max-time 20 -o /dev/null "https://flathub.org/api/v2/appstream/$app"
    echo "ok    $app is on Flathub"
done
