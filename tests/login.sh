#!/bin/bash
# Types passwords at the real lock and login screens, against the real PAM and greetd, inside a headless sway.
# usage: login.sh <password of this user>. It takes over greetd, so only in a throwaway container.
set -euo pipefail
[ "${CI:-}" = true ] || { echo "this changes /etc/greetd; run it in a throwaway container with CI=true"; exit 1; }

password=$1
repo=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
chmod 755 "$work"
XDG_RUNTIME_DIR=$(mktemp -d)
export XDG_RUNTIME_DIR
export WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 QT_QUICK_BACKEND=software
trap 'sudo pkill greetd || true; pkill sway || true' EXIT

fail() {
    echo "FAIL  $1"
    tail -n 20 "$work"/*.log
    exit 1
}

# until_true <seconds> <command>
until_true() {
    local tries=$(($1 * 10))
    shift
    until "$@" >/dev/null 2>&1; do
        tries=$((tries - 1))
        [ "$tries" -gt 0 ] || return 1
        sleep 0.1
    done
}

is_locked_by() {
    kill -0 "$1" 2>/dev/null
}

gone() {
    ! kill -0 "$1" 2>/dev/null
}

# Also creates /run/faillock, which a container has no boot to create.
sudo faillock --user "$(id -un)" --reset

echo "== lock screen"
cat >"$work/sway.conf" <<CONF
xwayland disable
exec foot sh -c 'cat >$work/typed'
CONF
sway -c "$work/sway.conf" >"$work/sway.log" 2>&1 &
until_true 10 test -e "$work/typed" || fail "the window behind the lock opens"
WAYLAND_DISPLAY=$(basename "$(find "$XDG_RUNTIME_DIR" -name 'wayland-*' ! -name '*.lock' | head -n 1)")
export WAYLAND_DISPLAY
sleep 1

# Qt loses the first key of a new virtual keyboard, so that one is a Shift.
keys=(-s 300 -d 20 -k Shift_L)

# How many wrong passwords PAM has seen. Without this, a password that never got there would pass as refused.
refused() {
    sudo faillock --user "$(id -un)" | grep -c '^[0-9]'
}

refused_is() {
    [ "$(refused)" = "$1" ]
}

# What reaches this window while the screen is locked is a leak.
type_line() {
    wtype "${keys[@]}" "$1" -k Return
    sleep "${2:-1}"
}

lock() {
    : >"$work/lock.log"
    "$repo/quicklock/quicklock" --no-color >"$work/lock.log" 2>&1 &
    locker=$!
    until_true 20 grep -q "Configuration Loaded" "$work/lock.log" || fail "quicklock starts"
    sleep 2
}

behind() {
    [ "$(cat "$work/typed")" = "$1" ] || fail "$2: the window behind got '$(tr '\n' ' ' <"$work/typed")'"
    echo "ok    $2"
}

type_line before
behind before "the window gets the keys while unlocked"

lock
type_line "not-$password"
until_true 10 refused_is 1 || fail "the wrong password reached PAM"
sleep 3
is_locked_by "$locker" || fail "a wrong password keeps it locked"
type_line "" 1
is_locked_by "$locker" || fail "an empty password keeps it locked"
behind before "a wrong or empty password keeps it locked"

# $locker is flock, and the shell is its child.
pkill -KILL -P "$locker"
until_true 5 gone "$locker" || fail "quicklock was killed"
sleep 1
type_line crashed
behind before "still locked after quicklock dies"

lock
type_line "$password"
until_true 10 gone "$locker" || fail "the right password unlocks"
type_line after
behind $'before\nafter' "the right password unlocks, even after a crash"
pkill sway || true

echo "== login screen"
sudo mkdir -p /usr/local/share/wayland-sessions /usr/share/quickgreet
sudo cp -r "$repo/quickgreet/." /usr/share/quickgreet/
# With arguments, like the uwsm session of Hyprland.
printf '[Desktop Entry]\nName=0 Test\nExec=sh -c "id -un >>%s/session; sleep 60"\n' "$work" |
    sudo tee /usr/local/share/wayland-sessions/0-test.desktop >/dev/null
touch "$work/session"
greeter_run="$work/greeter"
sudo install -d -m 700 -o greeter "$greeter_run"
sudo install -d -m 700 -o greeter /var/cache/quickgreet
printf 'xwayland disable\nexec /usr/share/quickgreet/quickgreet --no-color >%s/qs.log 2>&1\n' "$greeter_run" >"$work/greeter.conf"
sudo tee /etc/greetd/config.toml >/dev/null <<CONF
[terminal]
vt = "none"

[default_session]
command = "env XDG_RUNTIME_DIR=$greeter_run WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 QT_QUICK_BACKEND=software sway -c $work/greeter.conf"
user = "greeter"
CONF
# A container may not change its limits. This runs after the password was accepted, so it checks nothing.
sudo sed -i '/^session.*pam_limits/d' /etc/pam.d/system-auth
# shellcheck disable=SC2024
sudo greetd >"$work/greetd.log" 2>&1 &

# shellcheck disable=SC2033
greeter() {
    sudo -u greeter env XDG_RUNTIME_DIR="$greeter_run" WAYLAND_DISPLAY=wayland-1 "$@"
}

until_true 20 greeter grep -q "Configuration Loaded" "$greeter_run/qs.log" || fail "quickgreet starts under greetd"
sleep 2
sudo faillock --user "$(id -un)" --reset
greeter wtype "${keys[@]}" "$(id -un)" -k Tab "not-$password" -k Return
until_true 10 refused_is 1 || fail "the wrong password reached PAM"
sleep 3
[ ! -s "$work/session" ] || fail "a wrong password starts no session"
greeter pgrep -u greeter sway >/dev/null || fail "the login screen stays open after a wrong password"
echo "ok    a wrong password starts no session"
greeter wtype "${keys[@]}" "$password" -k Return
until_true 10 test -s "$work/session" || { greeter cat "$greeter_run/qs.log"; fail "the right password starts the session"; }
[ "$(cat "$work/session")" = "$(id -un)" ] || fail "the session belongs to $(cat "$work/session")"
echo "ok    the right password starts the session, as the right user"
