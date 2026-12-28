#!/bin/sh
set -eu

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
SELF=$(basename "$0")

# Dependencies that come in on their own (grim, slurp, libnotify, wl-clipboard via hyprshot/cliphist;
# lua-lpeg via vis-lexers; polkit, upower, ffmpeg, adwaita-fonts via other packages) are not listed,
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

GREETER_DIR=${QUICKGREET_DIR:-/var/lib/quickgreet}
VCONSOLE_CONF=${VCONSOLE_CONF:-/etc/vconsole.conf}
WANT_BLUETOOTH=no
WANT_THEME=no
KB_LAYOUT=""
KB_VARIANT=""

# Pinned to a commit, since its install script runs here.
THEME_REPO=https://github.com/vinceliuice/WhiteSur-icon-theme
THEME_TAG=2026-09-10
THEME_COMMIT=73d8040da51a9ed74e47c7366e7e9ff437601a5c
THEME_NAME=WhiteSur-red-dark
THEME_ALTERNATIVE=--alternative
DRY_RUN=no

die() {
    echo "error: $*" >&2
    exit 1
}

have() {
    command -v "$1" >/dev/null 2>&1
}

confirm() {
    printf '%s [y/N]: ' "$1"
    read -r reply
    case "$reply" in
        [yY] | [yY][eE][sS]) return 0 ;;
        *) return 1 ;;
    esac
}

ask_bluetooth() {
    if confirm "Install bluetooth support and enable its service?"; then
        WANT_BLUETOOTH=yes
    fi
}

ask_theme() {
    if confirm "Install the WhiteSur icon theme (red) and use it?"; then
        WANT_THEME=yes
        ask_alternative
    fi
}

# Enter, or nobody to answer, means yes.
ask_alternative() {
    printf 'Use the alternative app icons instead of the macOS ones (recommended)? [Y/n]: '
    read -r reply || echo
    case "$reply" in
        [nN] | [nN][oO]) THEME_ALTERNATIVE= ;;
    esac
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

valid_keyboard() {
    case "$1$2" in
        *[!A-Za-z0-9_,-]*) return 1 ;;
    esac
    ! have xkbcli || xkbcli compile-keymap --layout "$1" --variant "$2" >/dev/null 2>&1
}

# Only when nothing was picked yet: input.lua is what qsbar's Settings writes.
ask_keyboard() {
    [ ! -e "$CONFIG_DIR/hypr/hyprland/input.lua" ] || return 0
    read -r KB_LAYOUT KB_VARIANT <<EOF
$(system_keyboard)
EOF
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
    sudo pacman -Syu --needed "$@"
}

app_packages() {
    packages="$SHELL_PKGS $APPS"
    if [ "$WANT_BLUETOOTH" = yes ]; then
        packages="$packages $BLUETOOTH_PKGS"
    fi
    if has_backlight; then
        packages="$packages $BACKLIGHT_PKGS"
    fi
    if has_multilib; then
        packages="$packages $MULTILIB_PKGS"
    else
        # On stderr, because the caller reads the package list from stdout.
        echo "  multilib is disabled in /etc/pacman.conf, skipping:" $MULTILIB_PKGS >&2
    fi
    echo "$packages"
}

has_multilib() {
    pacman-conf --repo-list 2>/dev/null | grep -x multilib >/dev/null
}

has_backlight() {
    for dev in /sys/class/backlight/*; do
        [ -e "$dev" ] && return 0
    done
    return 1
}

install_flatpaks() {
    echo "==> Installing Flatpak apps"
    if ! have flatpak; then
        echo "  flatpak is not installed, skipping"
        return
    fi
    flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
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
    restart_desktop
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

    sudo systemctl enable greetd.service || echo "  could not enable greetd.service, disable the display manager it replaces first"
}

# Into ~/.local/share/icons. Returns 1 on failure, so --full can go on without the theme.
install_theme() {
    echo "==> Installing the WhiteSur icon theme"
    have git || { echo "  git is not installed, skipping"; return 1; }
    have gtk-update-icon-cache || install_packages gtk-update-icon-cache || return 1

    theme_dir=$(mktemp -d)
    if git -c advice.detachedHead=false clone -q --depth 1 --branch "$THEME_TAG" "$THEME_REPO" "$theme_dir/src" &&
        [ "$(git -C "$theme_dir/src" rev-parse HEAD)" = "$THEME_COMMIT" ] &&
        bash "$theme_dir/src/install.sh" --dest "${XDG_DATA_HOME:-$HOME/.local/share}/icons" --theme red $THEME_ALTERNATIVE >/dev/null; then
        rm -rf "$theme_dir"
    else
        rm -rf "$theme_dir"
        echo "  could not install $THEME_NAME" >&2
        return 1
    fi
    use_theme
}

# theme.lua is what qsbar's Settings and Hyprland read, xsettingsd.conf is for X11 apps.
use_theme() {
    for file in hypr/hyprland/theme.lua xsettingsd/xsettingsd.conf; do
        [ ! -f "$CONFIG_DIR/$file" ] || sed -i --follow-symlinks \
            -e "s/^\([[:space:]]*icon_theme = \)\"[^\"]*\"/\1\"$THEME_NAME\"/" \
            -e "s/^\(Net\/IconThemeName \)\"[^\"]*\"/\1\"$THEME_NAME\"/" \
            "$CONFIG_DIR/$file"
    done
    if have gsettings; then
        gsettings set org.gnome.desktop.interface icon-theme "$THEME_NAME" || true
    fi
    echo "  using $THEME_NAME"
}

enable_unit() {
    if systemctl cat "$1" >/dev/null 2>&1; then
        sudo systemctl enable --now "$1" || echo "  could not enable $1"
    else
        echo "  $1 is not installed, skipping"
    fi
}

enable_services() {
    echo "==> Enabling services"
    for unit in $SERVICES; do
        enable_unit "$unit"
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
        gsettings set org.gnome.desktop.interface color-scheme "prefer-dark"
    fi
}

run_fonts() {
    install_packages $FONTS
}

run_apps() {
    ask_bluetooth
    install_packages $(app_packages)
    install_flatpaks
    enable_services
    post_fixes
}

run_config() {
    check_dotfiles
    confirm "This overwrites files in $CONFIG_DIR and installs the login screen. Replaced files are backed up first. Continue?" || die "cancelled"
    ask_keyboard
    install_config
    write_keyboard
    install_greeter
}

run_update() {
    check_dotfiles
    update_config
    if [ -d /usr/share/quickgreet ]; then
        install_greeter
    fi
}

run_full() {
    check_dotfiles_dir
    confirm "Full install: overwrites $CONFIG_DIR, installs the login screen and every package listed. Continue?" || die "cancelled"
    ask_bluetooth
    ask_theme
    ask_keyboard
    install_packages $FONTS $(app_packages)
    have rsync || die "rsync is still not available after package install"
    install_flatpaks
    install_config
    write_keyboard
    [ "$WANT_THEME" = no ] || install_theme || echo "  going on without it"
    install_greeter
    enable_services
    post_fixes
}

run_restore() {
    have rsync || die "rsync is not installed (run: sudo pacman -S rsync)"
    pick_backup
    restore_backup
    if [ -d /usr/share/quickgreet ] && [ -d "$CONFIG_DIR/quickgreet" ]; then
        install_greeter
    fi
}

run_theme() {
    ask_alternative
    install_theme
}

run_greeter() {
    have rsync || die "rsync is not installed (run: sudo pacman -S rsync)"
    [ -d "$CONFIG_DIR/quickgreet" ] || die "no quickgreet/ in $CONFIG_DIR; install the config files first"
    confirm "Login screen only: installs greetd if missing, copies $CONFIG_DIR/quickgreet to /usr/share/quickgreet and enables greetd. Continue?" || die "cancelled"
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
    apps="$FONTS $APPS"
    ! has_backlight || apps="$apps $BACKLIGHT_PKGS"
    ! has_multilib || apps="$apps $MULTILIB_PKGS"
    # shellcheck disable=SC2086
    check_packages warn "apps and fonts" $apps
    check_flatpaks
    for unit in $SERVICES; do
        check_unit "$unit" warn
    done
    check_configs
    check_greeter
    if [ "$problems" -gt 0 ]; then
        echo "$problems to fix"
        exit 1
    fi
    echo "Nothing to fix."
}

run_preview() {
    check_dotfiles
    DRY_RUN=yes
    case "$1" in
        "" | --update) update_config ;;
        --config) install_config ;;
        *) die "--dry-run only works with --update or --config" ;;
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
    echo "10) Quit"
    printf "Choose [1-10]: "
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
        10) echo "Bye"; exit 0 ;;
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
  --full       Full install (fonts, programs, configs, login screen, services, and post-install fixes)
  --greeter    Install/update only the quickgreet login screen and enable greetd
  --theme      Install the WhiteSur icon theme (red) and use it
  --update     Update dotfiles, preserving local customizations and keeping one backup
  --restore    Put back the files saved in one of the ~/.config_backup_* folders
  --check      Look for missing packages, disabled services and config errors, without changing anything
  --dry-run [--update|--config]
               List the files --update (the default) or --config would add, replace or delete
  -h, --help   Show this help message and exit
EOF
}

case "${1:-}" in
    -h | --help)
        usage
        exit 0
        ;;
esac

if [ "${1:-}" = --dry-run ]; then
    run_preview "${2:-}"
    exit 0
fi

check_environment

case "${1:-}" in
    --fonts) run_fonts ;;
    --apps) run_apps ;;
    --config) run_config ;;
    --full) run_full ;;
    --greeter) run_greeter ;;
    --theme) run_theme ;;
    --update) run_update ;;
    --restore) run_restore ;;
    --check) run_check; exit 0 ;;
    "") menu ;;
    *) die "unknown option '$1'; run './$SELF --help' for usage" ;;
esac

echo "DONE!"
