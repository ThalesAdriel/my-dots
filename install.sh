#!/bin/sh
set -eu

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
SELF=$(basename "$0")

# Dependencies that come in on their own (grim, slurp, libnotify, wl-clipboard via hyprshot/cliphist;
# lua-lpeg via vis-lexers; python via mpv; polkit, upower, ffmpeg, adwaita-fonts via other packages) are not listed,
# so pacman keeps them marked as dependencies and removes them together with what pulled them in.

# ttf-jetbrains-mono-nerd already contains JetBrains Mono and the Nerd Font symbols.
# wqy-zenhei covers Chinese, Japanese and Korean in one package.
FONTS="
noto-fonts
noto-fonts-emoji
otf-font-awesome
ttf-jetbrains-mono-nerd
wqy-zenhei
"

SHELL_PKGS="
hyprland
quickshell
greetd
networkmanager
power-profiles-daemon
pipewire-alsa
pipewire-pulse
wireplumber
rtkit
"

APPS="
adw-gtk-theme
awww
cliphist
ddcutil
eza
fastfetch
fish
flatpak
fuzzel
gnome-keyring
gvfs-mtp
hypridle
hyprpicker
hyprshot
hyprsunset
kitty
luciole
mpv
ncdu
nwg-look
rsync
satty
starship
tesseract
tesseract-data-eng
vis
vis-lexers
xdg-desktop-portal-gtk
xdg-desktop-portal-hyprland
xdg-terminal-exec
xdg-user-dirs
xdg-utils
xsettingsd
"

# These only exist in the multilib repository, which a stock Arch leaves disabled.
MULTILIB_PKGS="
steam
"

# Installed from Flathub instead of pacman (autostart.lua runs the recorder through flatpak).
FLATPAKS="
com.dec05eba.gpu_screen_recorder
io.github.kolunmi.Bazaar
"

BLUETOOTH_PKGS="
bluez
bluez-utils
"

# Only useful when the machine has a backlight (laptops); desktops skip it.
BACKLIGHT_PKGS="
brightnessctl
"

SERVICES="
NetworkManager.service
power-profiles-daemon.service
"

# User-customized files preserved during --update if they already exist in $CONFIG_DIR.
LOCAL_CONFIGS="
hypr/hyprland/theme.lua
hypr/hyprland/monitors.lua
hypr/hyprland/gaming.lua
hypr/hyprland/autostart.lua
hypr/hyprland/input.lua
hypr/hyprland/user.lua
hypr/hypridle.conf
quicklock/quicklock.json
quickgreet/quickgreet.json
fish/fish_variables
xsettingsd/xsettingsd.conf
"

# Config files that live directly in $CONFIG_DIR instead of in a folder. --update keeps existing ones.
ROOT_CONFIGS="
starship.toml
pavucontrol.ini
"

# Folders that belong entirely to this repo. Only these are synced with --delete; the others
# also hold personal files (GIMP plug-ins, fish functions, wallpapers) that must stay.
OWNED_DIRS="
qsbar
quicklock
quickgreet
"

# What may be managing the network instead of NetworkManager, the one the bar talks to.
OTHER_NETWORKS="
connman
dhcpcd
iwd
systemd-networkd
"

GREETER_DIR=${QUICKGREET_DIR:-/var/lib/quickgreet}
VCONSOLE_CONF=${VCONSOLE_CONF:-/etc/vconsole.conf}
DISPLAY_MANAGER=${DISPLAY_MANAGER:-/etc/systemd/system/display-manager.service}
SYS_DIR=${SYS_DIR:-/sys}
WANT_BLUETOOTH=no
WANT_THEME=no
WANT_LOGIN=yes
WANT_NETWORK=yes
UNATTENDED=no
ON_TERMINAL=no
[ ! -t 1 ] || ON_TERMINAL=yes
SYNC_MODE=install
OWN_ICONS=""
OTHER_LOGIN=""
OTHER_NETWORK=""
CHANGES=""
KB_LAYOUT=""
KB_VARIANT=""

# Pinned to a commit, since its install script runs here.
THEME_REPO=https://github.com/vinceliuice/WhiteSur-icon-theme
THEME_TAG=2026-09-10
THEME_COMMIT=73d8040da51a9ed74e47c7366e7e9ff437601a5c
THEME_ALTERNATIVE=--alternative
THEME_COLOR=red

# The name of each color of the WhiteSur folders, and the color itself, to show it.
THEME_COLORS="
red 254;129;128
blue 118;204;246
purple 231;145;242
pink 254;133;189
orange 254;174;112
yellow 254;212;133
green 179;237;150
grey 143;143;143
nord 120;127;143
"

DRY_RUN=no

die() {
    echo "error: $*" >&2
    exit 1
}

have() {
    command -v "$1" >/dev/null 2>&1
}

# confirm <question> [yes]: the second one is what Enter, or nobody to answer, means.
confirm() {
    if [ "${2:-no}" = yes ]; then
        printf '%s [Y/n]: ' "$1"
    else
        printf '%s [y/N]: ' "$1"
    fi
    read -r reply || echo
    case "${reply:-${2:-no}}" in
        [yY] | [yY][eE][sS]) return 0 ;;
        *) return 1 ;;
    esac
}

ask_bluetooth() {
    if confirm "Install bluetooth support and enable its service?" "$WANT_BLUETOOTH"; then
        WANT_BLUETOOTH=yes
    else
        WANT_BLUETOOTH=no
    fi
}

# find_color <name or number>
find_color() {
    echo "$THEME_COLORS" | awk -v pick="$1" 'NF { n++ } NF && (pick == n || pick == $1) { print $1, $2; exit }'
}

color_names() {
    echo "$THEME_COLORS" | cut -d' ' -f1 | xargs
}

# A block of the color itself.
swatch() {
    [ "$ON_TERMINAL" = no ] || printf '\033[48;2;%sm    \033[0m ' "$(find_color "$1" | cut -d' ' -f2)"
}

# ask_theme [what happens without WhiteSur, for who can say no]
ask_theme() {
    without=${1:-}
    default=$THEME_COLOR
    echo "WhiteSur icons, by the color of the folders:"
    number=0
    for color in $(color_names); do
        number=$((number + 1))
        echo "  $number) $(swatch "$color")$color"
    done
    if [ -n "$without" ]; then
        echo "  0) none, $without"
        [ "$WANT_THEME" = yes ] || default=0
    fi

    while :; do
        printf 'Which one? [%s]: ' "$default"
        read -r reply || echo
        reply=${reply:-$default}
        if [ "$reply" = 0 ] && [ -n "$without" ]; then
            WANT_THEME=no
            return
        fi
        color=$(find_color "$reply")
        [ -z "$color" ] || break
        echo "  there is no \"$reply\""
    done
    WANT_THEME=yes
    THEME_COLOR=${color% *}
    ask_alternative
}

ask_alternative() {
    THEME_ALTERNATIVE=
    ! confirm "Use the alternative app icons instead of the macOS ones (recommended)?" yes || THEME_ALTERNATIVE=--alternative
}

vconsole() {
    sed -n "s/^$1=//p" "$VCONSOLE_CONF" 2>/dev/null | tr -d "\"'" | head -n 1
}

# The keyboard of the console, as "layout variant". Without a KEYMAP the console is us.
system_keyboard() {
    keymap=$(vconsole KEYMAP)
    kb_layout=$(vconsole XKBLAYOUT)
    kb_model=$(vconsole XKBMODEL)
    kb_variant=$(vconsole XKBVARIANT)
    if [ -z "$kb_layout" ]; then
        # shellcheck disable=SC2046
        set -- $(awk -v keymap="${keymap:-us}" '$1 == keymap { print $2, $3, $4; exit }' /usr/share/systemd/kbd-model-map 2>/dev/null)
        kb_layout=${1:-us}
        kb_model=${2:-}
        kb_variant=${3:--}
        [ "$kb_variant" != - ] || kb_variant=""
    fi
    # Systemd says abnt2 in the model, Hyprland's config here says it in the variant.
    if [ "$kb_layout" = br ] && [ "$kb_model" = abnt2 ] && [ -z "$kb_variant" ]; then
        kb_variant=abnt2
    fi
    echo "$kb_layout $kb_variant"
}

use_system_keyboard() {
    read -r KB_LAYOUT KB_VARIANT <<EOF
$(system_keyboard)
EOF
}

valid_keyboard() {
    case "$1$2" in
        *[!A-Za-z0-9_,-]*) return 1 ;;
    esac
    ! have xkbcli || xkbcli compile-keymap --layout "$1" --variant "$2" >/dev/null 2>&1
}

# Only when nothing was picked yet: input.lua is what qsbar's Settings writes.
ask_keyboard() {
    [ ! -e "$CONFIG_DIR/hypr/hyprland/input.lua" ] || return 0
    [ -n "$KB_LAYOUT" ] || use_system_keyboard
    tries=0
    while [ "$tries" -lt 3 ]; do
        tries=$((tries + 1))
        printf 'Keyboard for the desktop and the login screen [%s]: press Enter to accept or type another, like "us intl": ' "$KB_LAYOUT${KB_VARIANT:+ $KB_VARIANT}"
        read -r layout variant || { echo; return 0; }
        case "$layout" in
            "" | [yY] | [yY][eE][sS]) return 0 ;;
        esac
        if valid_keyboard "$layout" "$variant"; then
            KB_LAYOUT=$layout
            KB_VARIANT=$variant
            return 0
        fi
        echo "  there is no \"$layout${variant:+ $variant}\" keyboard"
    done
    echo "  using $KB_LAYOUT${KB_VARIANT:+ $KB_VARIANT}"
}

# Same format as qsbar, which fills in the rest with the values of general.lua.
write_keyboard() {
    [ -n "$KB_LAYOUT" ] || return 0
    [ "$KB_LAYOUT $KB_VARIANT" != "$(hypr_input kb_layout) $(hypr_input kb_variant)" ] || return 0
    cat >"$CONFIG_DIR/hypr/hyprland/input.lua" <<EOF
-- Managed by qsbar Settings -> Input.
-- qsbar-input: {"kb_layout":"$KB_LAYOUT","kb_variant":"$KB_VARIANT"}

hl.config({
	input = {
		kb_layout = "$KB_LAYOUT",
		kb_variant = "$KB_VARIANT",
	},
})
EOF
}

check_environment() {
    [ "$(id -u)" -ne 0 ] || die "do not run this as root; it installs into \$HOME and calls sudo itself"
    have sudo || die "sudo is not installed"
    have pacman || die "this installer is for Arch and pacman is not here"
}

check_dotfiles_dir() {
    [ -d "$SCRIPT_DIR/hypr" ] || die "no hypr/ next to $SELF; run it from inside the dotfiles folder"
}

check_dotfiles() {
    check_dotfiles_dir
    have rsync || die "rsync is not installed (run: sudo pacman -S rsync)"
}

install_packages() {
    echo "==> Installing packages"
    if [ "$UNATTENDED" = yes ]; then
        ! sudo pacman -Syu --needed --noconfirm "$@" || return 0
        echo "  pacman could not do it by itself, trying again with its questions"
    fi
    sudo pacman -Syu --needed "$@"
}

app_packages() {
    echo "$SHELL_PKGS $APPS"
    [ "$WANT_BLUETOOTH" = no ] || echo "$BLUETOOTH_PKGS"
    ! has_backlight || echo "$BACKLIGHT_PKGS"
    ! has_multilib || echo "$MULTILIB_PKGS"
    provider_packages
}

# Several packages can do these jobs, and the first one of pacman's list is the wrong one here: jack2, and the Vulkan
# driver of NVIDIA whatever the graphics card is. A job somebody already does stays with them.
provider_packages() {
    for package in pipewire-jack $(graphics_packages); do
        case "$package" in
            pipewire-jack) job=jack ;;
            *) job=$package ;;
        esac
        pacman -T "$job" >/dev/null || echo "$package"
    done
}

# The kernel driver in use by each graphics card.
graphics_drivers() {
    for card in "$SYS_DIR"/class/drm/card[0-9] "$SYS_DIR"/class/drm/card[0-9][0-9]; do
        [ ! -e "$card/device/driver" ] || basename "$(readlink -f "$card/device/driver")"
    done | sort -u
}

graphics_packages() {
    drivers=$(graphics_drivers)
    for driver in ${drivers:-none}; do
        case "$driver" in
            amdgpu | radeon) package=vulkan-radeon ;;
            i915 | xe) package=vulkan-intel ;;
            nouveau) package=vulkan-nouveau ;;
            # env.lua sends the video decoding of NVIDIA to libva-nvidia-driver.
            nvidia) package=nvidia-utils; echo libva-nvidia-driver ;;
            # Virtual machines.
            *) package=vulkan-swrast ;;
        esac
        echo "$package"
        ! has_multilib || echo "lib32-$package"
    done | sort -u
}

has_multilib() {
    pacman-conf --repo-list 2>/dev/null | grep -x multilib >/dev/null
}

has_backlight() {
    for dev in "$SYS_DIR"/class/backlight/*; do
        [ ! -e "$dev" ] || return 0
    done
    return 1
}

has_bluetooth() {
    for dev in "$SYS_DIR"/class/bluetooth/hci*; do
        [ ! -e "$dev" ] || return 0
    done
    # Before its module is loaded, an USB adapter still says what it is: wireless, radio, bluetooth.
    for dev in "$SYS_DIR"/bus/usb/devices/*; do
        kind=$(cat "$dev/bInterfaceClass" "$dev/bInterfaceSubClass" "$dev/bInterfaceProtocol" 2>/dev/null | tr -d '\n')
        [ "$kind" != e00101 ] || return 0
    done
    return 1
}

install_flatpaks() {
    echo "==> Installing Flatpak apps"
    if ! have flatpak; then
        echo "  flatpak is not installed, skipping"
        return
    fi
    if ! flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo; then
        echo "  could not add Flathub, skipping"
        return
    fi
    # shellcheck disable=SC2086
    flatpak install -y --noninteractive flathub $FLATPAKS || echo "  some Flatpak apps could not be installed"
}

mark_executables() {
    echo "==> Marking scripts as executable"
    LC_ALL=C find "$SCRIPT_DIR" -name .git -prune -o -type f -exec \
        awk -v src="$SCRIPT_DIR/" 'FNR == 1 && /^(#!|\177ELF)/ { print substr(FILENAME, length(src) + 1) } { nextfile }' {} + |
        while IFS= read -r file; do
            [ ! -f "$CONFIG_DIR/$file" ] || chmod 755 "$CONFIG_DIR/$file"
        done
}

bar_pid() {
    qs list -p "$CONFIG_DIR/qsbar/shell.qml" --any-display 2>/dev/null | sed -n 's/^  Process ID: //p'
}

# True when the bar was open and is not anymore: the next one has to find the notifications and the tray free.
# Not with qs kill, which makes it crash on the way out, and a bar that crashes opens itself again.
stop_bar() {
    [ -x "$CONFIG_DIR/qsbar/qsbar" ] || return 1
    bar=$(bar_pid)
    [ -n "$bar" ] || return 1
    # shellcheck disable=SC2086
    kill $bar 2>/dev/null || return 1
    for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
        [ -n "$(bar_pid)" ] || break
        sleep 0.1
    done
}

# Neither picks up an update for sure. Hyprland does not notice files that the backup moved away, and the bar cannot
# always load the new ones over the old, which leaves the keys of one version talking to the bar of the other.
restart_desktop() {
    have hyprctl || return 0
    hyprctl instances 2>/dev/null | sed -n 's/^instance \(.*\):$/\1/p' | while IFS= read -r instance; do
        echo "==> Reloading Hyprland and the bar"
        if ! hyprctl -i "$instance" reload >/dev/null 2>&1; then
            echo "  Hyprland did not answer, log out and in again"
        elif stop_bar; then
            hyprctl -i "$instance" dispatch "hl.dsp.exec_cmd([[$CONFIG_DIR/qsbar/qsbar]])" >/dev/null 2>&1 ||
                echo "  the bar did not open again, log out and in again"
        fi
    done
}

# For Settings to tell which version this is and what is new. Without git there is no version, only the folder.
remember_version() {
    state="${XDG_STATE_HOME:-$HOME/.local/state}/my-dots"
    commit=""
    [ ! -e "$SCRIPT_DIR/.git" ] || commit=$(git -C "$SCRIPT_DIR" rev-parse HEAD 2>/dev/null) || true
    mkdir -p "$state"
    printf '%s\n' "$commit" "$SCRIPT_DIR" > "$state/installed"
}

# Sync each top-level folder individually, so unrelated folders in $CONFIG_DIR are never touched.
# Files removed from the repo are only cleaned up inside OWNED_DIRS.
# Mode: "install" (a dated backup each time) or "update" (preserves LOCAL_CONFIGS, keeps only the last backup).
# --checksum, so a fresh clone with new dates does not count every file as replaced.
sync_dotfiles() {
    mode=$1
    backup=""

    if [ "$mode" = install ]; then
        backup="$HOME/.config_backup_$(date +%Y%m%d_%H%M%S)"
        final=$backup
        echo "==> Syncing dotfiles -> $CONFIG_DIR (with backup)"
    else
        echo "==> Updating dotfiles -> $CONFIG_DIR (preserving local customizations)"
        # Only takes the place of the previous one at the end. A leftover from an interrupted update is reused.
        final="$HOME/.config_backup_update"
        backup="$final.partial"
    fi

    if [ "$DRY_RUN" = yes ]; then
        # rsync needs a folder to compare with, and this one stays empty.
        backup=$(mktemp -d)
    fi
    [ "$DRY_RUN" = yes ] || mkdir -p "$CONFIG_DIR"
    [ -d "$backup" ] || mkdir -m 700 "$backup"

    for dir in "$SCRIPT_DIR"/*/; do
        [ -d "$dir" ] || continue
        name=$(basename "$dir")
        case "$name" in
            .git | tests | screenshots) continue ;;
        esac

        [ "$DRY_RUN" = yes ] || mkdir -p "$CONFIG_DIR/$name"

        set -- -a --checksum --info=stats1 --backup --backup-dir="$backup/$name" \
            --chmod=D755,F644 \
            --exclude=".git/" \
            --exclude=".gitignore" \
            --exclude="README*" \
            --exclude="LICENSE*" \
            --exclude="$SELF"

        for owned in $OWNED_DIRS; do
            [ "$name" != "$owned" ] || set -- "$@" --delete
        done

        if [ "$mode" = update ]; then
            for rel in $LOCAL_CONFIGS; do
                case "$rel" in
                    "$name"/*)
                        sub=${rel#"$name"/}
                        if [ -e "$CONFIG_DIR/$rel" ]; then
                            set -- "$@" --exclude="/$sub" --filter="P /$sub"
                        fi
                        ;;
                esac
            done
        fi

        mkdir -p "$backup/$name"
        label="$name/"
        run_rsync "$@" "$dir" "$CONFIG_DIR/$name/"
        rmdir "$backup/$name" 2>/dev/null || true
    done

    for file in $ROOT_CONFIGS; do
        if [ "$mode" = update ] && [ -e "$CONFIG_DIR/$file" ]; then
            continue
        fi
        label=""
        run_rsync -a --checksum --chmod=F644 --backup --backup-dir="$backup" "$SCRIPT_DIR/$file" "$CONFIG_DIR/"
    done

    if [ "$DRY_RUN" = yes ]; then
        rmdir "$backup"
        return
    fi
    remember_version

    if rmdir "$backup" 2>/dev/null; then
        echo "  nothing was replaced, no new backup"
    else
        if [ "$backup" != "$final" ]; then
            rm -rf "$final"
            mv "$backup" "$final"
        fi
        echo "  replaced files saved in $final"
    fi

    mark_executables
}

# One line per file whose content would change. Same options as the real sync, plus --dry-run.
preview_rsync() {
    rsync "$@" --dry-run --info=stats0 --out-format='%i %n' | sed -n \
        -e "s|^>f+++++++++ |  new      $label|p" \
        -e "s|^>f[^ ]* |  replace  $label|p" \
        -e "/\/\$/!s|^\*deleting *|  delete   $label|p"
}

run_rsync() {
    if [ "$DRY_RUN" = yes ]; then
        preview_rsync "$@"
    else
        rsync "$@"
    fi
}

install_config() {
    sync_dotfiles install
}

update_config() {
    sync_dotfiles update
}

# Newest first. A .partial comes from an --update that stopped halfway.
list_backups() {
    find "$HOME" -maxdepth 1 -type d -name '.config_backup_*' -printf '%T@ %p\n' | sort -rn | cut -d' ' -f2-
}

pick_backup() {
    backups=$(list_backups)
    [ -n "$backups" ] || die "no backup in $HOME/.config_backup_*"

    echo "Backups, newest first:"
    number=0
    while IFS= read -r dir; do
        number=$((number + 1))
        echo "$number) $(date -r "$dir" '+%Y-%m-%d %H:%M')  ${dir##*/}  ($(find "$dir" ! -type d | wc -l) files)"
    done <<EOF
$backups
EOF
    printf 'Restore which one? [1-%s, Enter cancels]: ' "$number"
    read -r choice || echo
    case "$choice" in
        "") die "cancelled" ;;
        0* | *[!0-9]*) die "invalid choice" ;;
    esac
    [ "$choice" -le "$number" ] || die "invalid choice"
    chosen=$(echo "$backups" | sed -n "${choice}p")
}

# What it replaces goes to a new backup, so a restore can be undone the same way.
restore_backup() {
    while undo="$HOME/.config_backup_$(date +%Y%m%d_%H%M%S)" && [ -e "$undo" ]; do
        sleep 1
    done
    mkdir -p "$CONFIG_DIR"
    mkdir -m 700 "$undo"

    echo "==> Restoring $chosen -> $CONFIG_DIR"
    # Only the files are listed: with the folders, rsync would also copy the 700 of the backup to $CONFIG_DIR.
    find "$chosen" ! -type d -printf '%P\0' |
        rsync -a --checksum --no-implied-dirs --from0 --files-from=- --info=name1 \
            --backup --backup-dir="$undo" "$chosen/" "$CONFIG_DIR/"

    if rmdir "$undo" 2>/dev/null; then
        echo "  nothing was replaced, no new backup"
    else
        echo "  replaced files saved in $undo"
    fi

    restart_desktop
}

# input.lua is written by qsbar's Settings and overrides general.lua, same as in hyprland.lua.
keyboard_config() {
    if grep -q '^[[:space:]]*kb_layout = "' "$CONFIG_DIR/hypr/hyprland/input.lua" 2>/dev/null; then
        echo hypr/hyprland/input.lua
    else
        echo hypr/hyprland/general.lua
    fi
}

hypr_input() {
    sed -n "s/^[[:space:]]*$1 = \"\([A-Za-z0-9_,-]*\)\",*\$/\1/p" "$CONFIG_DIR/$(keyboard_config)" 2>/dev/null | head -n 1
}

install_greeter() {
    echo "==> Installing the login screen (quickgreet)"
    if ! id greeter >/dev/null 2>&1 || ! have Hyprland || ! have qs; then
        echo "  greetd, Hyprland or quickshell is not installed, skipping"
        return
    fi

    sudo rsync -a --delete \
        --chown=root:root \
        --chmod=D755,F644 \
        --exclude="test/" \
        --exclude="README*" \
        --exclude="$SELF" \
        "$CONFIG_DIR/quickgreet/" /usr/share/quickgreet/
    sudo chmod 755 /usr/share/quickgreet/quickgreet
    sudo ln -sf /usr/share/quickgreet/quickgreet /usr/local/bin/quickgreet

    sudo install -d -m 755 -o "$(id -un)" "$GREETER_DIR"
    [ -e "$GREETER_DIR/quickgreet.json" ] || install -m 644 "$CONFIG_DIR/quickgreet/quickgreet.json" "$GREETER_DIR/"
    sudo install -d -m 700 -o greeter -g "$(id -gn greeter)" /var/cache/quickgreet

    greetd_config=/etc/greetd/config.toml
    vt=$(sed -n 's/^vt *= *//p' "$greetd_config" 2>/dev/null | head -n 1)
    layout=$(hypr_input kb_layout)
    variant=$(hypr_input kb_variant)
    # The same file qsbar writes when the layout changes in Settings.
    printf 'layout=%s\nvariant=%s\n' "${layout:-us}" "$variant" > "$GREETER_DIR/keyboard"
    [ ! -f "$greetd_config" ] || grep -q quickgreet "$greetd_config" || sudo cp "$greetd_config" "$greetd_config.bak"
    printf '[terminal]\nvt = %s\n\n[default_session]\ncommand = "env QUICKGREET_KB_LAYOUT=%s QUICKGREET_KB_VARIANT=%s Hyprland --config /usr/share/quickgreet/hyprland.lua"\nuser = "greeter"\n' \
        "${vt:-1}" "${layout:-us}" "$variant" | sudo tee "$greetd_config" >/dev/null
    echo "  keyboard ${layout:-us}, from $(keyboard_config)"

    if [ "$WANT_LOGIN" = no ]; then
        echo "  $OTHER_LOGIN stays as the login screen"
        return
    fi
    [ -z "$OTHER_LOGIN" ] || sudo systemctl disable "$OTHER_LOGIN.service" || true
    if sudo systemctl enable greetd.service; then
        [ -z "$OTHER_LOGIN" ] || echo "  to go back to $OTHER_LOGIN: sudo systemctl disable greetd && sudo systemctl enable $OTHER_LOGIN"
    else
        echo "  could not enable greetd.service${OTHER_LOGIN:+, $OTHER_LOGIN stays}"
        [ -z "$OTHER_LOGIN" ] || sudo systemctl enable "$OTHER_LOGIN.service" || true
    fi
}

# The login screen that is not greetd. ly does not use the name the others share, and both would open at the same time.
detect_login() {
    OTHER_LOGIN=""
    for link in "$DISPLAY_MANAGER" "${DISPLAY_MANAGER%/*}"/*.wants/ly@*.service; do
        [ -L "$link" ] || continue
        case "$link" in
            "$DISPLAY_MANAGER") name=$(readlink "$link") ;;
            *) name=$link ;;
        esac
        name=$(basename "$name" .service)
        [ "$name" = greetd ] || OTHER_LOGIN=$name
    done
}

# Only where it already is. Who went back to another login screen stays with that one.
refresh_greeter() {
    [ -d /usr/share/quickgreet ] || return 0
    detect_login
    [ -z "$OTHER_LOGIN" ] || WANT_LOGIN=no
    install_greeter
}

# Into ~/.local/share/icons. Returns 1 on failure, so --full can go on without the theme.
install_theme() {
    echo "==> Installing the WhiteSur icon theme, in $THEME_COLOR"
    have git || { echo "  git is not installed, skipping"; return 1; }
    have gtk-update-icon-cache || install_packages gtk-update-icon-cache || return 1

    # Its installer calls the blue one default, and leaves it out of the name.
    case "$THEME_COLOR" in
        blue) set -- default WhiteSur ;;
        *) set -- "$THEME_COLOR" "WhiteSur-$THEME_COLOR" ;;
    esac
    if grep -q 'color_scheme = "prefer-light"' "$CONFIG_DIR/hypr/hyprland/theme.lua" 2>/dev/null; then
        set -- "$1" "$2-light"
    else
        set -- "$1" "$2-dark"
    fi

    theme_dir=$(mktemp -d)
    if git -c advice.detachedHead=false clone -q --depth 1 --branch "$THEME_TAG" "$THEME_REPO" "$theme_dir/src" &&
        [ "$(git -C "$theme_dir/src" rev-parse HEAD)" = "$THEME_COMMIT" ] &&
        bash "$theme_dir/src/install.sh" --dest "${XDG_DATA_HOME:-$HOME/.local/share}/icons" --theme "$1" $THEME_ALTERNATIVE >/dev/null; then
        rm -rf "$theme_dir"
    else
        rm -rf "$theme_dir"
        echo "  could not install $2" >&2
        return 1
    fi
    use_theme "$2"
}

# theme.lua is what qsbar's Settings and Hyprland read, xsettingsd.conf is for X11 apps.
use_theme() {
    for file in hypr/hyprland/theme.lua xsettingsd/xsettingsd.conf; do
        [ ! -f "$CONFIG_DIR/$file" ] || sed -i --follow-symlinks \
            -e "s/^\([[:space:]]*icon_theme = \)\"[^\"]*\"/\1\"$1\"/" \
            -e "s/^\(Net\/IconThemeName \)\"[^\"]*\"/\1\"$1\"/" \
            "$CONFIG_DIR/$file"
    done
    if have gsettings; then
        gsettings set org.gnome.desktop.interface icon-theme "$1" || true
    fi
    echo "  using $1"
}

enable_unit() {
    if systemctl cat "$1" >/dev/null 2>&1; then
        sudo systemctl enable --now "$1" || echo "  could not enable $1"
    else
        echo "  $1 is not installed, skipping"
    fi
}

# Both at once would fight for the network, so nothing changes until the next boot and this install keeps its own.
replace_network() {
    if [ "$WANT_NETWORK" = no ]; then
        echo "  NetworkManager skipped, $OTHER_NETWORK stays"
        return
    fi
    if sudo systemctl enable NetworkManager.service; then
        for name in $OTHER_NETWORK; do
            sudo systemctl disable "$name.service" || echo "  could not disable $name"
        done
        echo "  NetworkManager takes over from $OTHER_NETWORK at the next boot, and asks for the Wi-Fi password again"
    else
        echo "  could not enable NetworkManager.service, $OTHER_NETWORK stays"
    fi
}

enable_services() {
    echo "==> Enabling services"
    for unit in $SERVICES; do
        if [ "$unit" = NetworkManager.service ] && [ -n "$OTHER_NETWORK" ]; then
            replace_network
        else
            enable_unit "$unit"
        fi
    done

    if [ "$WANT_BLUETOOTH" = yes ]; then
        enable_unit bluetooth.service
    else
        echo "  bluetooth skipped"
    fi

    sudo systemctl disable NetworkManager-wait-online.service || echo "  could not disable NetworkManager-wait-online.service"
}

post_fixes() {
    echo "==> Applying post-install fixes"

    if have xdg-user-dirs-update; then
        xdg-user-dirs-update
    fi

    if have gsettings; then
        gsettings set org.gnome.desktop.interface color-scheme "prefer-dark" || true
    fi
}

run_fonts() {
    install_packages $FONTS
}

run_apps() {
    ! has_bluetooth || WANT_BLUETOOTH=yes
    ask_bluetooth
    detect_network
    if [ -n "$OTHER_NETWORK" ] && ! confirm "NetworkManager, which the bar needs, takes the place of $OTHER_NETWORK at the next boot?" yes; then
        WANT_NETWORK=no
    fi
    has_multilib || echo "  multilib is disabled in /etc/pacman.conf, skipping:" $MULTILIB_PKGS >&2
    install_packages $(app_packages)
    enable_services
    post_fixes
    install_flatpaks
}

run_config() {
    check_dotfiles
    detect_login
    confirm "This overwrites files in $CONFIG_DIR and installs the login screen${OTHER_LOGIN:+, in place of $OTHER_LOGIN}. Replaced files are backed up first. Continue?" || die "cancelled"
    ask_keyboard
    install_config
    write_keyboard
    restart_desktop
    install_greeter
}

run_update() {
    check_dotfiles
    update_config
    restart_desktop
    refresh_greeter
    # The new version may need something that the one before did not.
    # shellcheck disable=SC2086
    missing=$(pacman -T $FONTS $SHELL_PKGS $APPS | tr '\n' ' ') || true
    [ -n "$missing" ] || return 0
    if [ "$ON_TERMINAL" = yes ] && confirm "Missing packages: ${missing% }. Install them now, along with the updates of the system?" yes; then
        # shellcheck disable=SC2086
        install_packages $missing
    else
        echo "Missing packages, run: sudo pacman -S --needed ${missing% }"
    fi
}

# The new version comes with an installer of its own, and that is the one that goes on.
run_upgrade() {
    check_dotfiles
    have git || die "git is not installed (run: sudo pacman -S git)"
    [ -e "$SCRIPT_DIR/.git" ] || die "$SCRIPT_DIR was not cloned with git, so there is nowhere to download from"
    echo "==> Downloading the newest version"
    git -C "$SCRIPT_DIR" pull --ff-only || die "git could not update $SCRIPT_DIR, so nothing was changed"
    exec "$SCRIPT_DIR/$SELF" --update
}

hyprland_option() {
    hyprctl -i 0 getoption "$1" 2>/dev/null | awk '/^str: / { value = $2 } /^set: true/ && value != "[[EMPTY]]" { print value }'
}

# Whatever is being typed with now: the one picked in Settings, the one of another Hyprland config, or the console's.
detect_keyboard() {
    [ ! -e "$CONFIG_DIR/hypr/hyprland/input.lua" ] || return 0
    if [ "$SYNC_MODE" = update ]; then
        KB_LAYOUT=$(hypr_input kb_layout)
        KB_VARIANT=$(hypr_input kb_variant)
    elif have hyprctl; then
        KB_LAYOUT=$(hyprland_option input:kb_layout)
        KB_VARIANT=$(hyprland_option input:kb_variant)
    fi
    if [ -z "$KB_LAYOUT" ] || ! valid_keyboard "$KB_LAYOUT" "$KB_VARIANT"; then
        use_system_keyboard
    fi
}

current_icons() {
    icons=$(sed -n 's/^[[:space:]]*icon_theme = "\([^"]*\)".*/\1/p' "$CONFIG_DIR/hypr/hyprland/theme.lua" 2>/dev/null) || true
    if [ -z "$icons" ] && have gsettings; then
        icons=$(gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null | tr -d "'") || true
    fi
    echo "$icons"
}

# WhiteSur only takes the place of the icons that nobody picked.
detect_icons() {
    icons=$(current_icons)
    case "$icons" in
        "" | Adwaita* | breeze* | gnome | hicolor) ;;
        *)
            for dir in "${XDG_DATA_HOME:-$HOME/.local/share}/icons" "$HOME/.icons" /usr/share/icons; do
                [ ! -d "$dir/$icons" ] || OWN_ICONS=$icons
            done
            ;;
    esac
    if [ -z "$OWN_ICONS" ] && [ "$SYNC_MODE" = install ]; then
        WANT_THEME=yes
    fi
}

# The color of the WhiteSur in use, so that Enter keeps it.
detect_color() {
    color=$(current_icons)
    case "$color" in
        WhiteSur | WhiteSur-dark | WhiteSur-light) color=blue ;;
        WhiteSur-*) color=${color#WhiteSur-} ;;
        *) return 0 ;;
    esac
    color=$(find_color "${color%-*}")
    [ -z "$color" ] || THEME_COLOR=${color% *}
}

detect_network() {
    ! systemctl is-enabled NetworkManager.service >/dev/null 2>&1 || return 0
    for name in $OTHER_NETWORKS; do
        ! systemctl is-enabled "$name.service" >/dev/null 2>&1 || OTHER_NETWORK="$OTHER_NETWORK${OTHER_NETWORK:+ }$name"
    done
}

dots_here() {
    [ -f "$CONFIG_DIR/qsbar/shell.qml" ]
}

detect() {
    # With these dots already here, --full is an --update that also looks after the packages.
    ! dots_here || SYNC_MODE=update
    ! has_bluetooth || WANT_BLUETOOTH=yes
    detect_keyboard
    detect_icons
    detect_color
    detect_network
    detect_login
    # Somebody had this login screen and went back to the other one.
    if [ -n "$OTHER_LOGIN" ] && [ "$SYNC_MODE" = update ] && [ -d /usr/share/quickgreet ]; then
        WANT_LOGIN=no
    fi
}

found() {
    printf '     %-10s %s\n' "$1" "$2"
}

# Same, with a number to change it.
option() {
    CHANGES="$CHANGES $1"
    number=$((number + 1))
    printf '  %s) %-10s %s\n' "$number" "$1" "$2"
}

# What is going to happen, in words of who is installing. Also puts together the list of packages.
describe() {
    PACKAGES="$FONTS $(app_packages)"
    # shellcheck disable=SC2086
    missing=$(pacman -T $PACKAGES | wc -l) || true
    drivers=$(graphics_drivers | tr '\n' ' ')
    CHANGES=""
    number=0

    echo "==== Full install, for this computer ===="
    found packages "$missing missing, installed with what they need, and the system is updated"
    case "$drivers" in
        "") found graphics "no driver found, the processor draws everything" ;;
        *nouveau*) found graphics "$drivers(NVIDIA's own driver is faster: https://wiki.archlinux.org/title/NVIDIA)" ;;
        *) found graphics "$drivers" ;;
    esac
    if has_multilib; then
        found steam yes
    else
        found steam "no, multilib is disabled in /etc/pacman.conf"
    fi

    if ! dots_here; then
        found dotfiles "new: they replace what is in $CONFIG_DIR, with a backup"
    elif [ "$SYNC_MODE" = update ]; then
        option dotfiles "already here: updated, and your settings stay"
    else
        option dotfiles "already here: your settings go back to the default, with a backup"
    fi

    if [ -n "$KB_LAYOUT" ]; then
        option keyboard "$KB_LAYOUT${KB_VARIANT:+ $KB_VARIANT}"
    else
        layout=$(hypr_input kb_layout)
        variant=$(hypr_input kb_variant)
        found keyboard "$layout${variant:+ $variant}, as in Settings"
    fi

    if [ "$WANT_THEME" = yes ]; then
        option icons "WhiteSur, $(swatch "$THEME_COLOR")$THEME_COLOR folders (or$(echo " $(color_names)" | sed "s/ $THEME_COLOR//"))"
    else
        option icons "$(kept_icons)"
    fi

    if [ "$WANT_BLUETOOTH" = yes ]; then
        option bluetooth yes
    elif has_bluetooth; then
        option bluetooth no
    else
        option bluetooth "no, there is no adapter"
    fi

    if [ -z "$OTHER_LOGIN" ]; then
        found login quickgreet
    elif [ "$WANT_LOGIN" = yes ]; then
        option login "quickgreet, in place of $OTHER_LOGIN"
    else
        option login "$OTHER_LOGIN stays"
    fi

    if [ -z "$OTHER_NETWORK" ]; then
        found network NetworkManager
    elif [ "$WANT_NETWORK" = yes ]; then
        option network "NetworkManager, in place of $OTHER_NETWORK from the next boot on (it asks for the Wi-Fi password again)"
    else
        option network "$OTHER_NETWORK stays, and the network part of the bar does not work"
    fi
}

kept_icons() {
    if [ "$SYNC_MODE" = update ]; then
        current_icons
    else
        echo "${OWN_ICONS:-Adwaita}"
    fi
}

flip() {
    if [ "$1" = yes ]; then echo no; else echo yes; fi
}

change() {
    case "$1" in
        dotfiles) if [ "$SYNC_MODE" = update ]; then SYNC_MODE=install; else SYNC_MODE=update; fi ;;
        keyboard) ask_keyboard ;;
        icons) ask_theme "stay with $(kept_icons)" ;;
        bluetooth) WANT_BLUETOOTH=$(flip "$WANT_BLUETOOTH") ;;
        login) WANT_LOGIN=$(flip "$WANT_LOGIN") ;;
        network) WANT_NETWORK=$(flip "$WANT_NETWORK") ;;
    esac
}

# False when a line changed, to show everything again.
go_on() {
    while :; do
        printf 'Enter to install, a number to change that line, n to cancel: '
        read -r reply || { echo; die "cancelled"; }
        case "$reply" in
            "" | [yY] | [yY][eE][sS]) return 0 ;;
            [nN] | [nN][oO]) die "cancelled" ;;
            [1-9])
                if [ "$reply" -le "$number" ]; then
                    change "$(echo "$CHANGES" | cut -d' ' -f $((reply + 1)))"
                    return 1
                fi
                ;;
        esac
        echo "  there is no \"$reply\""
    done
}

# The password once: downloading takes longer than sudo remembers it.
keep_sudo() {
    sudo -v || die "sudo did not accept the password"
    (while sleep 60 && kill -0 "$$" && sudo -n -v; do :; done) </dev/null >/dev/null 2>&1 &
    # shellcheck disable=SC2064
    trap "kill $! 2>/dev/null || true" EXIT
}

run_full() {
    check_dotfiles_dir
    detect
    describe
    until go_on; do
        describe
    done

    keep_sudo
    UNATTENDED=yes
    # shellcheck disable=SC2086
    install_packages $PACKAGES || die "pacman stopped, and the dotfiles were not touched"
    have rsync || die "rsync is still not available after package install"
    sync_dotfiles "$SYNC_MODE"
    write_keyboard
    if [ "$WANT_THEME" = yes ]; then
        install_theme || echo "  going on without it"
    elif [ "$SYNC_MODE" = install ] && [ -n "$OWN_ICONS" ]; then
        use_theme "$OWN_ICONS"
    fi
    restart_desktop
    if [ "$WANT_LOGIN" = yes ]; then
        install_greeter
    else
        refresh_greeter
    fi
    enable_services
    post_fixes
    # The slowest, and nothing depends on it.
    install_flatpaks
    if [ "$SYNC_MODE" = install ] || [ -n "$OTHER_LOGIN$OTHER_NETWORK" ]; then
        echo "Reboot to finish."
    fi
}

run_restore() {
    have rsync || die "rsync is not installed (run: sudo pacman -S rsync)"
    pick_backup
    restore_backup
    [ ! -d "$CONFIG_DIR/quickgreet" ] || refresh_greeter
}

# run_theme [color]
run_theme() {
    if [ -n "${1:-}" ]; then
        color=$(find_color "$1")
        [ -n "$color" ] || die "there is no $1, only: $(color_names)"
        THEME_COLOR=${color% *}
    else
        detect_color
        ask_theme
    fi
    install_theme
}

run_greeter() {
    have rsync || die "rsync is not installed (run: sudo pacman -S rsync)"
    [ -d "$CONFIG_DIR/quickgreet" ] || die "no quickgreet/ in $CONFIG_DIR; install the config files first"
    detect_login
    confirm "Login screen only: installs greetd if missing, copies $CONFIG_DIR/quickgreet to /usr/share/quickgreet and enables greetd${OTHER_LOGIN:+ in place of $OTHER_LOGIN}. Continue?" || die "cancelled"
    id greeter >/dev/null 2>&1 || install_packages greetd
    install_greeter
}

report() {
    printf '%-5s %s\n' "$1" "$2"
    [ "$1" != FAIL ] || problems=$((problems + 1))
}

# check_packages <FAIL|warn> <what they are> <packages>
check_packages() {
    level=$1
    what=$2
    shift 2
    missing=$(pacman -T "$@" | tr '\n' ' ') || true
    if [ -z "$missing" ]; then
        report ok "$what"
    else
        report "$level" "$what missing, run: sudo pacman -S --needed ${missing% }"
    fi
}

check_flatpaks() {
    missing=""
    for app in $FLATPAKS; do
        flatpak info "$app" >/dev/null 2>&1 || missing="$missing $app"
    done
    if [ -z "$missing" ]; then
        report ok "Flatpak apps"
    else
        report warn "Flatpak apps missing, run: flatpak install flathub$missing"
    fi
}

check_unit() {
    if systemctl is-enabled "$1" >/dev/null 2>&1; then
        report ok "$1"
    else
        report "$2" "$1 is not enabled, run: sudo systemctl enable $1"
    fi
}

check_configs() {
    if [ ! -f "$CONFIG_DIR/hypr/hyprland.lua" ]; then
        report FAIL "the config files are not in $CONFIG_DIR, run: ./$SELF --config"
        return
    fi
    if have Hyprland; then
        out=$(Hyprland --verify-config --config "$CONFIG_DIR/hypr/hyprland.lua" 2>&1) || true
        if [ "$(echo "$out" | tail -n 1)" = "config ok" ]; then
            report ok "Hyprland accepts the config"
        else
            report FAIL "Hyprland refuses the config:"
            echo "$out" | tail -n 5 | sed 's/^/        /'
        fi
    fi
    for file in quicklock/quicklock hypr/hyprland/scripts/power.sh; do
        [ -x "$CONFIG_DIR/$file" ] || report FAIL "$CONFIG_DIR/$file is missing or not executable, run: ./$SELF --update"
    done
    if have rsync; then
        changed=$( (DRY_RUN=yes; update_config) | grep -cE '^  (new|replace|delete) ') || true
        if [ "$changed" = 0 ]; then
            report ok "same files as this clone"
        else
            report warn "$changed files differ from this clone, see: ./$SELF --dry-run"
        fi
    fi
}

check_greeter() {
    if [ ! -x /usr/share/quickgreet/quickgreet ] || ! grep -q quickgreet /etc/greetd/config.toml 2>/dev/null; then
        report warn "the login screen is not installed, run: ./$SELF --greeter"
        return
    fi
    detect_login
    if [ -n "$OTHER_LOGIN" ]; then
        report warn "the login screen in use is $OTHER_LOGIN, to change it run: ./$SELF --greeter"
        return
    fi
    check_unit greetd.service FAIL
    layout=$(hypr_input kb_layout)
    variant=$(hypr_input kb_variant)
    if [ "$(cat "$GREETER_DIR/keyboard" 2>/dev/null)" = "$(printf 'layout=%s\nvariant=%s' "$layout" "$variant")" ]; then
        report ok "login screen, keyboard $layout${variant:+ $variant}"
    else
        report FAIL "the login screen and the desktop use different keyboards, run: ./$SELF --greeter"
    fi
}

# Only reads. FAIL is for what breaks the desktop, warn for what may be on purpose.
run_check() {
    problems=0
    # shellcheck disable=SC2086
    check_packages FAIL "desktop packages" $SHELL_PKGS
    apps="$FONTS $APPS $(provider_packages)"
    ! has_bluetooth || apps="$apps $BLUETOOTH_PKGS"
    ! has_backlight || apps="$apps $BACKLIGHT_PKGS"
    ! has_multilib || apps="$apps $MULTILIB_PKGS"
    # shellcheck disable=SC2086
    check_packages warn "apps and fonts" $apps
    check_flatpaks
    for unit in $SERVICES; do
        check_unit "$unit" warn
    done
    ! has_bluetooth || check_unit bluetooth.service warn
    check_configs
    check_greeter
    if [ "$problems" -gt 0 ]; then
        echo "$problems to fix"
        exit 1
    fi
    echo "Nothing to fix."
}

run_preview() {
    DRY_RUN=yes
    case "$1" in
        "" | --update) check_dotfiles; update_config ;;
        --config) check_dotfiles; install_config ;;
        --full)
            check_environment
            check_dotfiles_dir
            detect
            describe
            if have rsync; then
                sync_dotfiles "$SYNC_MODE"
            else
                echo "  rsync is not here yet, so there is no list of files"
            fi
            echo "Nothing was changed."
            return
            ;;
        *) die "--dry-run only works with --update, --config or --full" ;;
    esac
    if [ "$1" = --config ] || [ -d /usr/share/quickgreet ]; then
        echo "  the login screen in /usr/share/quickgreet would be refreshed too"
    fi
    if [ "$1" = --config ] && [ ! -e "$CONFIG_DIR/hypr/hyprland/input.lua" ]; then
        echo "  the keyboard would be asked, and saved in hypr/hyprland/input.lua"
    fi
    echo "Nothing was changed."
}

menu() {
    echo "==== Hyprland dotfiles installer ===="
    echo "1) Fonts only"
    echo "2) Programs only"
    echo "3) Config files only"
    echo "4) Full install (config + fonts + programs)"
    echo "5) Login screen only"
    echo "6) Update configs (keep local settings)"
    echo "7) WhiteSur icon theme only"
    echo "8) Restore a backup"
    echo "9) Check this installation"
    echo "10) Download the newest version and update"
    echo "11) Quit"
    printf "Choose [1-11]: "
    read -r choice

    case "$choice" in
        1) run_fonts ;;
        2) run_apps ;;
        3) run_config ;;
        4) run_full ;;
        5) run_greeter ;;
        6) run_update ;;
        7) run_theme ;;
        8) run_restore ;;
        9) run_check; exit 0 ;;
        10) run_upgrade ;;
        11) echo "Bye"; exit 0 ;;
        *) die "invalid choice" ;;
    esac
}

usage() {
    cat <<EOF
Usage: ./$SELF [OPTION]

Run without arguments to open the interactive menu, or pass one option:

  --fonts      Install font packages only
  --apps       Install shell & app packages (optional Bluetooth), Flatpak apps, enable services, and apply post-install fixes
  --config     Sync dotfiles into \$XDG_CONFIG_HOME (backing up replaced files) and install quickgreet
  --full       Full install (fonts, programs, configs, login screen, services, and post-install fixes),
               for what it finds on this computer; shows it and asks only once
  --greeter    Install/update only the quickgreet login screen and enable greetd
  --theme [COLOR]
               Install the WhiteSur icon theme and use it. Asks for the color without one, which can be:
               $(color_names)
  --update     Update dotfiles, preserving local customizations and keeping one backup
  --upgrade    Download the newest version first (git pull), then do the same as --update
  --restore    Put back the files saved in one of the ~/.config_backup_* folders
  --check      Look for missing packages, disabled services and config errors, without changing anything
  --dry-run [--update|--config|--full]
               List the files --update (the default) or --config would add, replace or delete;
               with --full, also what it finds on this computer
  -h, --help   Show this help message and exit
EOF
}

preview=no
option=""
color=""
for arg; do
    case "$arg" in
        -h | --help)
            usage
            exit 0
            ;;
        --dry-run) preview=yes ;;
        *)
            if [ -z "$option" ]; then
                option=$arg
            elif [ "$option" = --theme ] && [ -z "$color" ]; then
                color=$arg
            else
                die "one option at a time, '$arg' is one too many; run './$SELF --help' for usage"
            fi
            ;;
    esac
done

if [ "$preview" = yes ]; then
    run_preview "$option"
    exit 0
fi

check_environment

case "$option" in
    --fonts) run_fonts ;;
    --apps) run_apps ;;
    --config) run_config ;;
    --full) run_full ;;
    --greeter) run_greeter ;;
    --theme) run_theme "$color" ;;
    --update) run_update ;;
    --upgrade) run_upgrade ;;
    --restore) run_restore ;;
    --check) run_check; exit 0 ;;
    "") menu ;;
    *) die "unknown option '$option'; run './$SELF --help' for usage" ;;
esac

echo "DONE!"
