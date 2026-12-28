#!/usr/bin/env python3
"""Puts each bug back, one at a time, and fails if the tests do not notice.

The same tests have to pass first on an untouched copy, so a broken test cannot count as a catch.
"""
import re
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent

MUTATIONS = [
    ("--delete in every folder", "install.sh", "set -- -a --checksum", "set -- -a --delete --checksum", "test_install.Update.test_keeps_personal_files"),
    ("--delete in every folder on --config", "install.sh", "set -- -a --checksum", "set -- -a --delete --checksum", "test_install.Config.test_keeps_personal_files"),
    ("no --delete at all", "install.sh", 'set -- "$@" --delete', ":", "test_install.Update.test_cleans_stale_files_only_in_owned_folders"),
    ("fish_variables not preserved", "install.sh", "fish/fish_variables\n", "", "test_install.Update.test_keeps_local_configs"),
    ("--update overwrites starship.toml", "install.sh", "            continue\n        fi\n        label=", "            :\n        fi\n        label=", "test_install.Update.test_keeps_local_configs"),
    ("starship.toml not installed", "install.sh", 'ROOT_CONFIGS="\nstarship.toml\n', 'ROOT_CONFIGS="\n', "test_install.Config.test_empty_home_gets_everything"),
    ("no backup of root configs", "install.sh", '--chmod=F644 --backup --backup-dir="$backup"', "--chmod=F644", "test_install.Config.test_everything_replaced_or_removed_is_in_the_backup"),
    ("tests copied to ~/.config", "install.sh", ".git | tests |", ".git |", "test_install.Config.test_repo_only_folders_stay_out"),
    ("greeter ignores input.lua", "install.sh", "        echo hypr/hyprland/input.lua", "        echo hypr/hyprland/general.lua", "test_install.GreeterKeyboard.test_input_lua_wins"),
    ("greeter always reads input.lua", "install.sh", "        echo hypr/hyprland/general.lua", "        echo hypr/hyprland/input.lua", "test_install.GreeterKeyboard.test_defaults_to_general_lua"),
    ("brightness keys swapped", "hypr/hyprland/keybinds.lua", 'BrightnessUp", script("brightness.sh", "--key-up")', 'BrightnessUp", script("brightness.sh", "--key-down")', "test_keybinds.Keybinds.test_default_direction"),
    ("no lock without hypridle", "hypr/hyprland/scripts/power.sh", '  pgrep -x hypridle >/dev/null || exec sh "$HOME/.config/quicklock/quicklock"\n', "", "test_keybinds.Keybinds.test_lock_with_and_without_hypridle"),
    ("inverted option ignored", "hypr/hyprland/scripts/brightness.sh", '"invert_brightness_keys":true', '"nothing":true', "test_keybinds.Keybinds.test_inverted_direction"),
    ("inverted option always on", "hypr/hyprland/scripts/brightness.sh", '"invert_brightness_keys":true', "", "test_keybinds.Keybinds.test_input_lua_from_before_the_option"),
    ("option not saved", "qsbar/services/InputConfig.qml", "    onInvertBrightnessKeysChanged: root.scheduleSave()\n", "", "test_qml.BrightnessOption.test_toggle_is_saved_and_reaches_the_key"),
    ("option not read back", "qsbar/services/InputConfig.qml", 'typeof src.invert_brightness_keys === "boolean" ? src.invert_brightness_keys : d.invert_brightness_keys', "d.invert_brightness_keys", "test_qml.BrightnessOption.test_toggle_is_saved_and_reaches_the_key"),
    ("toggle does nothing", "qsbar/modules/settings/KeyboardPage.qml", "InputConfig.invertBrightnessKeys = !InputConfig.invertBrightnessKeys", "{}", "test_qml.BrightnessOption.test_toggle_is_saved_and_reaches_the_key"),
    ("unknown type in a panel", "qsbar/modules/Shelf.qml", "BarPopup {", "BarPopupp {", "test_qml.EveryFileLoads.test_qsbar"),
    ("steam requested without multilib", "install.sh", '! has_multilib || echo "$MULTILIB_PKGS"', 'echo "$MULTILIB_PKGS"', "test_install.Packages.test_steam_is_skipped_without_multilib"),
    ("no backup on --update", "install.sh", '--info=stats1 --backup --backup-dir="$backup/$name"', "--info=stats1", "test_install.Update.test_refreshes_the_rest_and_backs_it_up"),
    ("every file counts as replaced", "install.sh", "set -- -a --checksum", "set -- -a --ignore-times", "test_install.Update.test_same_content_with_another_date_is_not_backed_up"),
    ("--dry-run writes files", "install.sh", 'rsync "$@" --dry-run', 'rsync "$@"', "test_install.DryRun.test_update"),
    ("--dry-run hides deletions", "install.sh", "deleting *|", "nothing *|", "test_install.DryRun.test_update"),
    ("layout not sent to the greeter", "qsbar/services/InputConfig.qml", "        greeterFile.setText(", "        String(", "test_qml.GreeterKeyboard.test_layout_picked_in_settings_reaches_the_login_screen"),
    ("greeter ignores the saved layout", "quickgreet/hyprland.lua", "    if saved_layout then", "    if false then", "test_qml.GreeterKeyboard.test_layout_picked_in_settings_reaches_the_login_screen"),
    ("old saved layout survives an install", "install.sh", ' > "$GREETER_DIR/keyboard"', ' > /dev/null', "test_install.GreeterKeyboard.test_a_new_install_replaces_an_old_saved_layout"),
    ("theme from an unknown commit", "install.sh", ' = "$THEME_COMMIT" ]', ' != "" ]', "test_install.Theme.test_another_commit_is_refused"),
    ("keyboard always Brazilian", "install.sh", "    install_config\n    write_keyboard\n", "    install_config\n", "test_install.GreeterKeyboard.test_comes_from_the_system"),
    ("keyboard asked over the one in Settings", "install.sh", '    [ ! -e "$CONFIG_DIR/hypr/hyprland/input.lua" ] || return 0\n', "", "test_install.GreeterKeyboard.test_never_changes_the_one_picked_in_settings"),
    ("typed keyboard not checked", "install.sh", 'if valid_keyboard "$layout" "$variant"', "if true", "test_install.GreeterKeyboard.test_my_answer_wins"),
    ("--check always passes", "install.sh", '[ "$1" != FAIL ] ||', "true ||", "test_install.Check.test_broken_hyprland_config"),
    ("restore keeps no way back", "install.sh", '--backup --backup-dir="$undo" ', "", "test_install.Restore.test_undoes_an_install_and_can_be_undone"),
    ("restore copies the folder permissions", "install.sh", " --no-implied-dirs", "", "test_install.Restore.test_folder_permissions_stay"),
    ("restore lists the oldest first", "install.sh", "sort -rn | cut", "sort -n | cut", "test_install.Restore.test_restores_the_one_i_picked"),
    ("alternative icons are not the default", "install.sh", "(recommended)?\" yes || THEME", "(recommended)?\" || THEME", "test_install.Theme.test_alternative_icons_unless_i_say_no"),
    ("theme installed but not used", "install.sh", '    use_theme "$2"\n', "", "test_install.Theme.test_red_is_the_default_and_is_turned_on"),
    ("--full asks for nothing", "install.sh", "    until go_on; do", "    until true; do", "test_install.Full.test_nothing_happens_without_a_yes"),
    ("--full installs without an answer", "install.sh", 'read -r reply || { echo; die "cancelled"; }', "read -r reply || echo", "test_install.Full.test_nothing_happens_without_a_yes"),
    ("--full leaves the questions to pacman", "install.sh", "    UNATTENDED=yes\n", "", "test_install.Full.test_one_question"),
    ("pacman gives up on the first conflict", "install.sh", '! sudo pacman -Syu --needed --noconfirm "$@" || return 0', 'sudo pacman -Syu --needed --noconfirm "$@"; return 0', "test_install.Full.test_pacman_asks_when_it_has_to"),
    ("NVIDIA driver on any computer", "install.sh", "amdgpu | radeon) package=vulkan-radeon", "amdgpu | radeon) package=nvidia-utils", "test_install.Full.test_the_driver_of_each_graphics_card"),
    ("only one graphics card", "install.sh", "    done | sort -u\n}\n\ngraphics_packages", "    done | sort -u | head -n 1\n}\n\ngraphics_packages", "test_install.Full.test_the_driver_of_each_graphics_card"),
    ("lib32 driver without multilib", "install.sh", '! has_multilib || echo "lib32-$package"', 'echo "lib32-$package"', "test_install.Full.test_the_driver_of_each_graphics_card"),
    ("jack2 replaced", "install.sh", "pipewire-jack) job=jack ;;", "pipewire-jack) job=$package ;;", "test_install.Full.test_what_already_does_the_job_stays"),
    ("USB bluetooth adapter not seen", "install.sh", '[ "$kind" != e00101 ]', "true", "test_install.Full.test_bluetooth_only_with_an_adapter"),
    ("any USB device is a bluetooth adapter", "install.sh", '[ "$kind" != e00101 ]', '[ -z "$kind" ]', "test_install.Full.test_bluetooth_only_with_an_adapter"),
    ("my icons replaced", "install.sh", '        "" | Adwaita* | breeze* | gnome | hicolor) ;;\n        *)', "        *) ;;\n        nothing)", "test_install.Full.test_icons"),
    ("icons that are gone stay", "install.sh", '[ ! -d "$dir/$icons" ] || OWN_ICONS', "OWN_ICONS", "test_install.Full.test_icons"),
    ("--full over these dots resets the settings", "install.sh", "! dots_here || SYNC_MODE=update", ":", "test_install.Full.test_over_these_dots_my_settings_stay"),
    ("--full over these dots brings WhiteSur back", "install.sh", 'if [ -z "$OWN_ICONS" ] && [ "$SYNC_MODE" = install ]; then', 'if [ -z "$OWN_ICONS" ]; then', "test_install.Full.test_over_these_dots_the_keyboard_written_in_general_lua_stays"),
    ("keyboard of general.lua lost", "install.sh", '    if [ "$SYNC_MODE" = update ]; then\n        KB_LAYOUT', "    if false; then\n        KB_LAYOUT", "test_install.Full.test_over_these_dots_the_keyboard_written_in_general_lua_stays"),
    ("keyboard Hyprland made up", "install.sh", "/^set: true/ && value", "/^set: / && value", "test_install.Full.test_keyboard"),
    ("another login screen left on", "install.sh", '    [ -z "$OTHER_LOGIN" ] || sudo systemctl disable "$OTHER_LOGIN.service" || true\n', "", "test_install.Full.test_takes_the_place_of_another_login_screen"),
    ("no login screen left", "install.sh", '        [ -z "$OTHER_LOGIN" ] || sudo systemctl enable "$OTHER_LOGIN.service" || true\n', "", "test_install.Full.test_takes_the_place_of_another_login_screen"),
    ("network lost in the middle", "install.sh", 'sudo systemctl disable "$name.service"', 'sudo systemctl disable --now "$name.service"', "test_install.Full.test_takes_the_place_of_another_network_manager"),
    ("iwd disabled under NetworkManager", "install.sh", "    ! systemctl is-enabled NetworkManager.service >/dev/null 2>&1 || return 0\n", "", "test_install.Full.test_takes_the_place_of_another_network_manager"),
    ("no Flathub, no install", "install.sh", '        echo "  could not add Flathub, skipping"\n        return\n', "        return 1\n", "test_install.Full.test_goes_on_without_flathub"),
    ("no theme, no install", "install.sh", 'install_theme || echo "  going on without it"', "install_theme", "test_install.Full.test_goes_on_when_the_theme_fails"),
    ("numbers one line off", "install.sh", "$((reply + 1))", "$((reply + 0))", "test_install.Full.test_change"),
    ("a changed line does not change back", "install.sh", "then echo no; else echo yes; fi", "then echo no; else echo no; fi", "test_install.Full.test_change_twice_is_no_change"),
    ("Enter replaces my own icons", "install.sh", '        [ "$WANT_THEME" = yes ] || default=0\n', "", "test_install.Full.test_enter_keeps_my_own_icons"),
    ("color picked and not used", "install.sh", "    THEME_COLOR=${color% *}\n    ask_alternative", "    ask_alternative", "test_install.Theme.test_each_color_by_name_or_number"),
    ("blue unknown to WhiteSur", "install.sh", "blue) set -- default WhiteSur ;;", "blue) set -- blue WhiteSur ;;", "test_install.Theme.test_each_color_by_name_or_number"),
    ("Enter goes back to red", "install.sh", "        detect_color\n        ask_theme", "        ask_theme", "test_install.Theme.test_enter_keeps_the_color_in_use"),
    ("dark icons on a light desktop", "install.sh", 'set -- "$1" "$2-light"', 'set -- "$1" "$2-dark"', "test_install.Theme.test_light_icons_for_a_light_desktop"),
    ("color codes in a pipe", "install.sh", '    [ "$ON_TERMINAL" = no ] || printf', "    printf", "test_install.Theme.test_colors_are_shown_on_a_terminal"),
    ("--dry-run after the option ignored", "install.sh", "--dry-run) preview=yes ;;", '--dry-run) [ -n "$option" ] || preview=yes ;;', "test_install.DryRun.test_in_any_order"),
    ("second option ignored", "install.sh", '                die "one option at a time', '                echo "one option at a time', "test_install.DryRun.test_two_options_are_refused"),
    ("ly not seen", "install.sh", "ly@*.service; do", "nothing@*.service; do", "test_install.Full.test_ly_has_a_name_of_its_own"),
    ("--apps cuts the network off", "install.sh", "    ask_bluetooth\n    detect_network\n", "    ask_bluetooth\n", "test_install.Packages.test_another_network_manager_is_not_cut_off"),
    ("missing packages kept quiet", "install.sh", '        echo "Missing packages, run', '        : "Missing packages, run', "test_install.Update.test_says_what_the_new_version_needs"),
    ("app launcher with other icons", "hypr/hyprland/scripts/launcher.sh", '${icons:+"--icon-theme=$icons"}', "", "test_keybinds.Keybinds.test_app_launcher_has_the_icons_of_the_theme"),
    ("Plank ignores the monitor", "qsbar/services/PlankService.qml", "const wins = root.windowsFrom(item, monitor);", "const wins = item.windows || [];", "test_qml.PlankMonitor.test_window_of_the_clicked_monitor_wins"),
    ("Plank stays on the focused window", "qsbar/services/PlankService.qml", "wins.find(w => !w.focused) || wins[0]", "wins[0]", "test_qml.PlankMonitor.test_next_window_stays_on_the_monitor"),
    ("every monitor has every window", "qsbar/services/PlankService.qml", "monitor < 0 || win.monitor === monitor", "true", "test_qml.PlankMonitor.test_only_the_windows_of_each_monitor"),
    ("bar on every monitor", "qsbar/shell.qml", "model: Monitors.bar", "model: Quickshell.screens", "test_qml.Monitors.test_each_on_the_monitor_i_picked"),
    ("Plank on every monitor", "qsbar/modules/Plank.qml", "Monitors.plank : []", "Quickshell.screens : []", "test_qml.Monitors.test_each_on_the_monitor_i_picked"),
    ("nothing left when the monitor is unplugged", "qsbar/services/Monitors.qml", "picked.length > 0 ? picked : connected.slice(0, 1)", "picked", "test_qml.Monitors.test_an_unplugged_monitor_comes_back"),
    ("Plank over the windows takes their space", "qsbar/services/PlankService.qml", "!root.autoHide && !Settings.plankOverWindows", "!root.autoHide", "test_qml.Monitors.test_plank_over_the_windows"),
    ("right click opens no page", "qsbar/modules/SettingsWindow.qml", "                scope.showPage(page);\n", "                {}\n", "test_qml.RightClick.test_bluetooth"),
    ("cable opens the Wi-Fi page", "qsbar/modules/NetworkIndicator.qml", "Network.wifiDevice !== null && !Network.wired", "true", "test_qml.RightClick.test_network"),
    ("dark leaves GTK 3 light", "qsbar/services/SystemTheme.qml", '            root.set("gtk_theme", gtkTheme);\n', "            {}\n", "test_qml.GtkTheme.test_follows_light_and_dark"),
    ("Adwaita stays light", "qsbar/services/SystemTheme.qml", '? "adw-gtk3" : plain', '? "Adwaita" : plain', "test_qml.GtkTheme.test_adwaita_has_a_dark_version"),
    ("missing wallpaper folder looks empty", "qsbar/services/Wallpaper.qml", 'echo "e does not exist"; ', "", "test_qml.WallpaperFolder.test_missing_folder_is_not_an_empty_one"),
    ("old default wallpaper folder", "qsbar/config/Settings.qml", '"~/.config/wallpapers"', '"~/Pictures/wallpapers"', "test_qml.WallpaperFolder.test_default_is_where_the_installer_puts_them"),
    ("$HOME not expanded", "qsbar/config/Paths.qml", "~|\\$HOME|", "~|", "test_qml.WallpaperFolder.test_home_can_be_written_in_any_way"),
    ("folder picked and not saved", "qsbar/modules/settings/FieldRow.qml", "                fieldRow.committed(path);\n", "", "test_qml.WallpaperFolder.test_picker_opens_inside_settings_and_saves"),
    ("charger not read", "qsbar/services/Battery.qml", 'root.online = kv["online"] === "1";', "", "test_qml.BatteryIcon.test_not_charging_shows_the_charger"),
    ("charger next to a full battery", "qsbar/modules/BatteryIndicator.qml", "if (Battery.pluggedIn && !root.full)", "if (Battery.pluggedIn)", "test_qml.BatteryIcon.test_full_is_only_the_battery"),
    ("USB-C charger ignored", "qsbar/services/Battery.qml", "Mains|USB)", "Mains)", "test_qml.BatteryIcon.test_usb_c_charger"),
    ("icon over the percentage", "qsbar/modules/BatteryIndicator.qml", 'root.powerGlyph !== "" && !root.showInsideNumber', 'root.powerGlyph !== ""', "test_qml.BatteryIcon.test_percentage_inside_moves_the_icon_out"),
    ("same slot for every icon", "qsbar/components/IconStack.qml", "root.iconWidth + Theme.iconSlack", "Theme.iconSize + Theme.iconSlack", "test_qml.IconSpacing.test_same_gap_between_all_icons"),
    ("date away from the icons", "qsbar/modules/DateField.qml", "leftPadding: Theme.textPadding", "leftPadding: 8", "test_qml.IconSpacing.test_same_gap_between_all_icons"),
    ("lock preview apart from the lock screen", "quicklock/config/Config.qml", "root.clockSize * 12 / 13", "root.clockSize * 11 / 13", "test_qml.ScreenPreviews.test_lock_is_the_real_one"),
    ("login preview apart from the login screen", "quickgreet/ui/LoginCard.qml", "Config.showAvatar ? 147 : 28", "Config.showAvatar ? 140 : 28", "test_qml.ScreenPreviews.test_greeter_is_the_real_one"),
    ("lock screen ignores where the field was put", "quicklock/ui/Surface.qml", "Config.inside(Config.fieldX,", "Config.inside(0,", "test_qml.ScreenPreviews.test_lock_is_the_real_one"),
    ("dragged past the edge", "qsbar/modules/settings/PreviewPart.qml", "Math.min(Math.max(value, half), room - half)", "value", "test_qml.ScreenPreviews.test_nothing_leaves_the_screen"),
    ("drag not saved in pixels of the screen", "qsbar/modules/settings/PreviewPart.qml", "part.place(body.from.x + x, body.from.y + y, true);", "part.place(body.from.x + x * part.stage.zoom, body.from.y + y, true);", "test_qml.ScreenPreviews.test_drag_on_the_lock_screen"),
    ("corner does nothing", "qsbar/modules/settings/PreviewPart.qml", "part.resized(grip.from * grip.distance(event) / grip.reach);", "{}", "test_qml.ScreenPreviews.test_the_corner_and_the_keys"),
    ("dragged things land anywhere but where they were left", "qsbar/modules/settings/GreeterPreview.qml", "GreetConfig.cardY = root.fraction(middleY, root.screenHeight);", "{}", "test_qml.ScreenPreviews.test_drag_on_the_login_screen"),
    ("login screen ignores where the card was put", "quickgreet/ui/Surface.qml", "Config.place(Config.cardX,", "Config.place(-1,", "test_qml.ScreenPreviews.test_greeter_is_the_real_one"),
    ("coffee past the edge of the lock screen", "quicklock/config/Config.qml", "Math.min(room - size, fraction * room - size / 2)", "fraction * room - size / 2", "test_qml.ScreenPreviews.test_lock_is_the_real_one"),
    ("layout does not bring the card back", "qsbar/services/GreetConfig.qml", "        adapter.cardPosition = side;\n        adapter.cardX = -1;\n", "        adapter.cardPosition = side;\n", "test_qml.ScreenPreviews.test_layouts_of_the_login_screen"),
    ("settings closed by the compositor stay closed", "qsbar/modules/SettingsWindow.qml", "            onClosed: scope.close()\n", "", "test_qml.SettingsWindow.test_closed_from_outside_opens_again"),
    ("settings on another workspace just close", "qsbar/modules/SettingsWindow.qml", "scope.open && windowLoader.item.active", "scope.open", "test_qml.SettingsWindow.test_is_not_closed_from_another_workspace"),
    ("settings tiled by Hyprland", "hypr/hyprland/rules.lua", "^(preferences-system)$", "^(settings)$", "test_qml.SettingsWindow.test_opens_and_closes"),
    ("empty shelf stays after the drag", "qsbar/modules/Shelf.qml", "root.shown && ShelfService.brief && !root.attended", "false", "test_qml.Shelf.test_comes_down_where_the_drag_is_and_leaves_with_it"),
    ("shelf leaves with what was dropped on it", "qsbar/services/ShelfService.qml", "            root.brief = false;\n            root.flashStatus(added", "            root.flashStatus(added", "test_qml.Shelf.test_a_drop_stays"),
    ("shelf on every monitor", "qsbar/modules/Shelf.qml", "ShelfService.open && ShelfService.monitor === root.monitor", "ShelfService.open", "test_qml.Shelf.test_comes_down_where_the_drag_is_and_leaves_with_it"),
    ("shelf asked for where there is no bar", "qsbar/services/ShelfService.qml", 'names.indexOf(root.asked) !== -1 ? root.asked : names[0] || ""', "root.asked", "test_qml.Shelf.test_on_a_monitor_without_a_bar"),
    ("Esc asks for a picture", "hypr/hyprland/scripts/screenshot_text.sh", '  [ -n "$region" ] || exit 0\n', "", "test_keybinds.TextRecognition.test_esc_does_nothing"),
    ("text of the screen read as markup", "hypr/hyprland/scripts/screenshot_text.sh", "s/&/\\&amp;/g; ", "", "test_keybinds.TextRecognition.test_copies_what_was_selected"),
    ("downloaded languages not found", "hypr/hyprland/scripts/screenshot_text.sh", 'for folder in "$downloaded" ', "for folder in ", "test_keybinds.TextRecognition.test_shows_the_region_and_then_its_words"),
    ("only English with the bar closed", "hypr/hyprland/scripts/screenshot_text.sh", '    languages+="+$(basename "$file" .traineddata)"\n', "    :\n", "test_keybinds.TextRecognition.test_copies_everything_with_the_bar_closed"),
    ("nothing copied over what was copied", "hypr/hyprland/scripts/screenshot_text.sh", "=~ [^[:space:]] ]]", "=~ . ]]", "test_keybinds.TextRecognition.test_no_text_closes_and_leaves_the_clipboard_alone"),
    ("frozen screen left behind", "hypr/hyprland/scripts/screenshot_text.sh", '  kill "$still" 2>/dev/null || true\n', "", "test_keybinds.TextRecognition.test_shows_the_region_and_then_its_words"),
    ("frozen screen when the capture fails", "hypr/hyprland/scripts/screenshot_text.sh", '  if [ -n "$region" ] && grim -g "$region" "$picture"; then\n', '  [ -z "$region" ] || grim -g "$region" "$picture"\n  if [ -n "$region" ]; then\n', "test_keybinds.TextRecognition.test_a_picture_that_cannot_be_read"),
    ("screen moves before the bar is over it", "hypr/hyprland/scripts/screenshot_text.sh", '  if [ -n "$region" ] && grim', '  kill "$still"; sleep 0.1\n  if [ -n "$region" ] && grim', "test_keybinds.TextRecognition.test_shows_the_region_and_then_its_words"),
    ("dozens of spaces between two columns", "hypr/hyprland/scripts/screenshot_text.sh", "tr -s ' ' <", "cat <", "test_keybinds.TextRecognition.test_copies_everything_with_the_bar_closed"),
    ("spaces made up in Japanese", "hypr/hyprland/scripts/screenshot_text.sh", '(before == "" ? "" : " ") $12', '" " $12', "test_keybinds.TextRecognition.test_shows_the_region_and_then_its_words"),
    ("nothing found and still reading", "hypr/hyprland/scripts/screenshot_text.sh", '  [ -z "$shown" ] || bar words "$picture" "" || true\n', "", "test_keybinds.TextRecognition.test_no_text_closes_and_leaves_the_clipboard_alone"),
    ("picture over the wrong place", "qsbar/modules/TextSelection.qml", "Qt.rect(x - screen.x,", "Qt.rect(x,", "test_qml.TextSelection.test_over_the_place_it_came_from"),
    ("late words on the next picture", "qsbar/modules/TextSelection.qml", "if (picture !== scope.picture)", "if (scope.picture === \"\")", "test_qml.TextSelection.test_one_after_the_other"),
    ("words of the picture before", "qsbar/modules/TextSelection.qml", "blockAllReads", "blockLoading", "test_qml.TextSelection.test_one_after_the_other"),
    ("a word out of an empty line", "qsbar/modules/TextSelection.qml", '            const cells = row.split("\\t");\n            if (cells.length < 6)\n                continue;\n            const [line, x, y, width, height] = cells.map(Number);', '            const [line, x, y, width, height, text] = row.split("\\t");\n            if (!text)\n                continue;\n            const cells = [line, x, y, width, height, text];', "test_qml.TextSelection.test_one_after_the_other"),
    ("only selects forwards", "qsbar/modules/TextSelection.qml", "Math.min(scope.from, scope.to)", "scope.from", "test_qml.TextSelection.test_drag_and_copy"),
    ("a drag that ends outside closes", "qsbar/modules/TextSelection.qml", "!pointer.dragging && !shot", "!shot", "test_qml.TextSelection.test_drag_and_copy"),
    ("three clicks are one", "qsbar/modules/TextSelection.qml", "pointer.clicks === 3", "pointer.clicks === 4", "test_qml.TextSelection.test_clicks"),
    ("a click outside does nothing", "qsbar/modules/TextSelection.qml", '                            scope.close();\n                    }\n\n                    Timer', '                            {}\n                    }\n\n                    Timer', "test_qml.TextSelection.test_clicks"),
    ("Enter copies nothing", "qsbar/modules/TextSelection.qml", "            scope.copyAll();\n", "            {}\n", "test_qml.TextSelection.test_keyboard"),
    ("half a download counts", "qsbar/services/Ocr.qml", '-o "$part" "$3', '-o "$1/$2.traineddata" "$3', "test_qml.TextLanguages.test_failed_download"),
    ("downloaded but not read", "qsbar/services/Ocr.qml", "                root.setOn(downloader.code, true);\n", "                {}\n", "test_qml.TextLanguages.test_download_and_remove"),
    ("second download forgotten", "qsbar/services/Ocr.qml", "            Qt.callLater(root.next);\n", "", "test_qml.TextLanguages.test_two_at_once"),
    ("removed but still on", "qsbar/services/Ocr.qml", "        root.setOn(code, false);\n", "", "test_qml.TextLanguages.test_download_and_remove"),
    ("held volume key goes straight to the ceiling", "qsbar/modules/MediaKeys.qml", " || Date.now() - root.steppedAt < root.stepInterval", "", "test_qml.VolumeKeys.test_presses"),
    ("volume up lowers what the panel set", "qsbar/modules/MediaKeys.qml", "Math.max(root.maximum, audio.volume)", "root.maximum", "test_qml.VolumeKeys.test_presses"),
    ("old keys and old bar after an update", "install.sh", "    update_config\n    restart_desktop\n", "    update_config\n", "test_install.RunningDesktop.test_the_new_keys_and_the_new_bar"),
    ("old keys with the new bar", "install.sh", 'if ! hyprctl -i "$instance" reload >/dev/null 2>&1; then', "if false; then", "test_install.RunningDesktop.test_the_new_keys_and_the_new_bar"),
    ("new bar over the old one", "install.sh", "        [ -n \"$(bar_pid)\" ] || break\n", "        break\n", "test_install.RunningDesktop.test_the_new_keys_and_the_new_bar"),
    ("bar closed in the way that crashes it", "install.sh", "kill $bar 2>/dev/null", 'qs kill -p "$CONFIG_DIR/qsbar/shell.qml"', "test_install.RunningDesktop.test_the_new_keys_and_the_new_bar"),
    ("bar opened by the update", "install.sh", "        elif stop_bar; then", "        elif stop_bar || true; then", "test_install.RunningDesktop.test_a_closed_bar_stays_closed"),
    ("old version not back on the screen after a restore", "install.sh", "saved in $undo\"\n    fi\n\n    restart_desktop\n", "saved in $undo\"\n    fi\n", "test_install.RunningDesktop.test_restore_too"),
    ("volume key leaves it muted", "qsbar/modules/MediaKeys.qml", "        audio.muted = false;\n", "", "test_qml.VolumeKeys.test_presses"),
    ("volume key on no output", "qsbar/modules/MediaKeys.qml", "if (audio === null || Date.now()", "if (Date.now()", "test_qml.VolumeKeys.test_presses"),
    ("volume toast in Do Not Disturb", "qsbar/services/Notifications.qml", "        if (root.shouldPopup())\n            root.pushPopup(keyToast);", "        root.pushPopup(keyToast);", "test_qml.VolumeKeys.test_presses"),
    ("volume keys without a sound", "qsbar/modules/MediaKeys.qml", "        sound.running = true;\n", "", "test_qml.VolumeKeys.test_presses"),
    ("a key nobody listens to", "hypr/hyprland/keybinds.lua", 'bar("volume-mute")', 'bar("volume-off")', "test_keybinds.Keybinds.test_the_keys_of_the_bar_have_someone_listening"),
    ("volume keys swapped", "hypr/hyprland/keybinds.lua", 'RaiseVolume", bar("volume-up")', 'RaiseVolume", bar("volume-down")', "test_keybinds.Keybinds.test_the_keys_of_the_bar_have_someone_listening"),
    ("shortcut without a name in Settings", "qsbar/modules/settings/KeybindsPage.qml", '"region-edit"', '"region_edit"', "test_qml.ShortcutNames.test_every_shortcut_has_a_name"),
    ("login screen wakes the portal", "quickgreet/quickgreet", "export QT_NO_XDG_DESKTOP_PORTAL=1\n", "", "test_qml.LoginAlone.test_the_login_screen_does_not_wake_the_portal"),
    ("wallpaper replaced at every login", "qsbar/services/Wallpaper.qml", "] || waiting=yes\n                ;;\n            \"\")", "] || :\n                ;;\n            \"\")", "test_qml.DesktopPictures.test_the_picture_i_chose_stays"),
    ("first wallpaper asked before awww is up", "qsbar/services/Wallpaper.qml", "for try in 1 2 3 4 5 6 7 8 9 10; do", "for try in 1; do", "test_qml.DesktopPictures.test_the_first_login_gets_a_picture"),
    ("black desktop on the first login", "qsbar/services/Wallpaper.qml", "        if (fresh.length > 0)", "        if (false)", "test_qml.DesktopPictures.test_the_first_login_gets_a_picture"),
    ("a color of mine replaced", "qsbar/services/Wallpaper.qml", '*"color: 000000"*)', '*"color: "*)', "test_qml.DesktopPictures.test_a_color_of_mine_stays"),
    ("new monitor stays black", "qsbar/services/Wallpaper.qml", "        function onScreensChanged(): void {\n            root.fill();\n", "        function onScreensChanged(): void {\n", "test_qml.DesktopPictures.test_a_new_monitor_gets_the_one_of_the_other"),
    ("a GIF comes up by itself", "qsbar/services/Wallpaper.qml", '.filter(path => !path.toLowerCase().endsWith(".gif"))', "", "test_qml.DesktopPictures.test_one_after_the_other"),
    ("a new picture each minute", "qsbar/services/Wallpaper.qml", "        Settings.wallpaperChangedAt = Date.now();\n        root.advancing", "        root.advancing", "test_qml.DesktopPictures.test_by_itself"),
    ("each wait a minute longer", "qsbar/services/Wallpaper.qml", " * 60000 - 30000", " * 60000 + 2000", "test_qml.DesktopPictures.test_when_it_is_time"),
    ("night light forgotten at login", "qsbar/services/NightLight.qml", "exitCode !== 0 && applyProcess.tries < 20", "false", "test_qml.NightLight.test_is_back_at_login"),
    ("schedule over my hand", "qsbar/services/NightLight.qml", "        if (last.at <= Settings.nightLightDecidedAt)\n            return;\n", "", "test_qml.NightLight.test_the_schedule"),
    ("schedule off after midnight", "qsbar/services/NightLight.qml", "for (const day of [-1, 0])", "for (const day of [0])", "test_qml.NightLight.test_the_schedule"),
    ("sunset of the other side of the world", "qsbar/services/NightLight.qml", "/ 86400000 - longitude / 360", "/ 86400000 + longitude / 360", "test_qml.NightLight.test_the_sun"),
    ("old names of time zones", "qsbar/services/NightLight.qml", '$1 == "L" && $3 == zone { zone = $2 } ', "", "test_qml.NightLight.test_where_the_computer_is"),
    ("battery warning repeated", "qsbar/modules/BatteryWarnings.qml", " || (root.below !== 0 && line >= root.below)", "", "test_qml.BatteryWarnings.test_once_at_each_line"),
    ("battery warning again around the line", "qsbar/modules/BatteryWarnings.qml", "Battery.percent > 25", "Battery.percent > 20", "test_qml.BatteryWarnings.test_around_the_line"),
    ("battery warning while it charges", "qsbar/modules/BatteryWarnings.qml", "!root.draining || ", "", "test_qml.BatteryWarnings.test_nothing_while_it_charges"),
    ("battery only read with its icon on the bar", "qsbar/services/Battery.qml", " || root.guarded\n", "\n", "test_qml.BatteryWarnings.test_already_low_at_login"),
    ("battery warning in Do Not Disturb", "qsbar/services/Notifications.qml", "        if (root.batteryRunningOut(notification))\n            return true;\n", "", "test_qml.BatteryWarnings.test_not_silenced"),
    ("the knob only slides", "qsbar/components/Toggle.qml", "readonly property real stretch: 1.5", "readonly property real stretch: 0", "test_qml.Toggles.test_squash_and_stretch"),
    ("the knob stops without squashing", "qsbar/components/Toggle.qml", "Easing.OutBack", "Easing.OutCubic", "test_qml.Toggles.test_squash_and_stretch"),
    ("the knob leaves its track", "qsbar/components/Toggle.qml", "Math.min(Math.max(root.position, 0), 1)", "root.position", "test_qml.Toggles.test_squash_and_stretch"),
    ("toggles of the Startup page jump", "qsbar/modules/settings/StartupPage.qml", "model: StartupApps.entries.length", "model: StartupApps.entries", "test_qml.Toggles.test_squash_and_stretch"),
    ("red line only around the toast", "qsbar/components/BarOutline.qml", "        if (!root.hasBar)\n            return `M ", "        if (true)\n            return `M ", "test_qml.CriticalToast.test_follows_the_bar"),
    ("red line over the toast", "qsbar/components/BarOutline.qml", "root.block.width + root.half", "root.block.width - root.half * 3", "test_qml.CriticalToast.test_follows_the_bar"),
    ("red line after the critical one is gone", "qsbar/modules/NotificationPopups.qml", "opacity: root.integrated && root.critical", "opacity: root.integrated", "test_qml.CriticalToast.test_follows_the_bar"),
    ("red line past the round corners of the bar", "qsbar/modules/NotificationPopups.qml", "!Settings.outerCorners ? Settings.barRadius : 0", "false ? Settings.barRadius : 0", "test_qml.CriticalToast.test_a_bar_with_round_corners"),
    ("red line on a monitor without the bar", "qsbar/modules/NotificationPopups.qml", "Monitors.bar.includes(root.screen)", "true", "test_qml.CriticalToast.test_a_monitor_without_the_bar"),
    ("red line ahead of the toast", "qsbar/modules/NotificationPopups.qml", "wrapper.created && root.backingWindowVisible", "wrapper.created", "test_qml.CriticalToast.test_comes_down_with_the_toast"),
    ("toast at its full size from the start", "qsbar/modules/NotificationPopups.qml", " || (root.integrated && !wrapper.open)", "", "test_qml.CriticalToast.test_comes_down_with_the_toast"),
    ("toast window bigger than it needs", "qsbar/modules/NotificationPopups.qml", "return height > 0 ? Math.ceil(height) + root.barCorner + outline.thickness : 0;", "return Math.ceil(height) + root.barCorner + outline.thickness;", "test_qml.CriticalToast.test_comes_down_with_the_toast"),
    ("toast pulled from the middle of the screen", "hypr/hyprland/rules.lua", '	animation = "fade",\n', "", "test_qml.CriticalToast.test_appears_in_place"),
    ("toast without the blur of the bar", "qsbar/config/Theme.qml", 'Settings.panelBlur || Settings.barBlur ? "qsbar-blur-toast"', 'Settings.panelBlur ? "qsbar-blur-toast"', "test_qml.CriticalToast.test_appears_in_place"),
    ("asks for a new version each time", "qsbar/services/Updates.qml", "> 20 * 3600000", "> 0", "test_qml.NewVersions.test_once_a_day"),
    ("asks for a new version after a no", "qsbar/services/Updates.qml", "        if (Settings.updateCheck)\n", "", "test_qml.NewVersions.test_not_when_i_said_no"),
    ("a change of the CI as something new", "qsbar/services/Updates.qml", "            if (root.hiddenKinds.indexOf(change.kind) === -1)\n    ", "", "test_qml.NewVersions.test_what_is_new"),
    ("welcome at every login", "qsbar/shell.qml", "running: Settings.firstRun", "running: true", "test_qml.FirstLogin.test_welcome_only_once"),
    ("welcome teaches a key that does nothing", "qsbar/modules/settings/WelcomePage.qml", 'combo: "Super + V"', 'combo: "Super + J"', "test_qml.ShortcutNames.test_the_welcome_teaches_keys_that_exist"),
    ("a key I took away still listed", "qsbar/modules/settings/KeybindsPage.qml", "pageRoot.own.unbound.indexOf(item.combo) === -1", "true", "test_qml.ShortcutNames.test_mine_are_there_too"),
    ("my keybinds overwritten by the update", "install.sh", "hypr/hyprland/user.lua\n", "", "test_install.Update.test_keeps_local_configs"),
    ("the old installer goes on after the download", "install.sh", '    exec "$SCRIPT_DIR/$SELF" --update\n', "    run_update\n", "test_install.Upgrade.test_downloads_and_installs"),
    ("download mixed with my own changes", "install.sh", "pull --ff-only", "pull --no-rebase --no-edit", "test_install.Upgrade.test_my_own_changes_are_not_lost"),
    ("version not written down", "install.sh", "    fi\n    remember_version\n", "    fi\n", "test_install.Upgrade.test_update_only_installs_what_is_here"),
    ("version written down by --dry-run", "install.sh", '    mode=$1\n    backup=""\n', '    mode=$1\n    backup=""\n    remember_version\n', "test_install.Upgrade.test_dry_run_is_not_an_install"),
    ("missing packages installed without asking", "install.sh", '[ "$ON_TERMINAL" = yes ] && confirm', '[ "$ON_TERMINAL" = yes ] || confirm', "test_install.Update.test_offers_to_install_it_on_a_terminal"),
    ("lock screen without the picture of the desktop", "quicklock/config/PathPicker.qml", 'done; " + root.otherwise', 'done"', "test_qml.LockWallpaper.test_the_one_of_the_desktop_until_there_is_another"),
    ("my own wallpaper shipped to everybody", "quicklock/quicklock.json", '"wallpaper": ""', '"wallpaper": "/dev/null"', "test_qml.LockWallpaper.test_the_one_of_the_desktop_until_there_is_another"),
    ("tray order not saved", "qsbar/services/TrayLayout.qml", "        Settings.trayOrder = order;\n", "", "test_qml.TrayDrag.test_reorder_is_saved"),
    ("icon outside hidden with the tray", "qsbar/modules/TrayDrawer.qml", "root.expanded || trayEntry.outside", "root.expanded", "test_qml.TrayDrag.test_out_of_the_tray_and_back"),
    ("closed app loses its place", "qsbar/services/TrayLayout.qml", "Settings.trayOrder.concat(root", "[].concat(root", "test_qml.TrayDrag.test_a_closed_app_keeps_its_place"),
    ("closed tray does not open for the drag", "qsbar/modules/TrayDrawer.qml", "        if (!outside)\n            root.expanded = true;\n", "", "test_qml.TrayDrag.test_dragging_to_the_closed_tray_opens_it"),
    ("untouched icons shuffled", "qsbar/services/TrayLayout.qml", "order.length + root.keys.indexOf(key)", "order.length", "test_qml.TrayDrag.test_reorder_is_saved"),
    ("a drag also clicks", "qsbar/modules/TrayDrawer.qml", "                    if (trayMouse.moved)\n                        return;\n", "", "test_qml.TrayDrag.test_reorder_is_saved"),
    ("Electron apps mixed up", "qsbar/services/TrayLayout.qml", '(generic ? item.title || item.tooltipTitle : "")', '""', "test_qml.TrayDrag.test_electron_apps_are_told_apart"),
    ("shaders compiled at every start", "qsbar/qsbar", 'mkdir -p "${mark%/*}" && printf \'%s\\n\' "$version" >"$mark" || :', ":", "test_install.NvidiaShaders.test_once_per_version"),
    ("new shaders not compiled", "qsbar/qsbar", ' $(cksum <"$DIR/shaders.qml")', "", "test_install.NvidiaShaders.test_once_per_version"),
    ("bar waits for the shaders", "qsbar/qsbar", "timeout 3 qs", "timeout 20 qs", "test_install.NvidiaShaders.test_the_bar_does_not_wait_for_ever"),
    ("no bar without a cache folder", "qsbar/qsbar", '>"$mark" || :', '>"$mark"', "test_install.NvidiaShaders.test_the_bar_opens_even_if_the_mark_cannot_be_written"),
    ("shaders window stays", "qsbar/shaders.qml", "currentFrame > 5", "false", "test_qml.ShellStarts.test_the_shaders_are_drawn_and_it_leaves"),
    ("kept awake after the bar is gone", "qsbar/modules/HyprSync.qml", "--mode=block cat;", "--mode=block sleep 60;", "test_qml.NothingLeftBehind.test_what_the_bar_started_ends_with_it"),
    ("clipboard watched after the bar is gone", "qsbar/services/CopySound.qml", '"setpriv", "--pdeathsig", "TERM", ', "", "test_qml.NothingLeftBehind.test_what_the_bar_started_ends_with_it"),
]


def attempt(mutation):
    name, file, old, new, test = mutation
    with tempfile.TemporaryDirectory(prefix="my-dots-mutation-") as tmp:
        copy = Path(tmp) / "repo"
        shutil.copytree(REPO, copy, ignore=shutil.ignore_patterns(".git", "*.png", "*.jpg", "__pycache__"))

        def run():
            return subprocess.run([sys.executable, "-m", "unittest", test], cwd=copy / "tests", text=True, capture_output=True, timeout=120)

        clean = run()
        if clean.returncode != 0:
            return name, "the test already fails without the bug\n" + clean.stderr
        target = copy / file
        text = target.read_text()
        if old not in text:
            return name, f"text to replace not found in {file}; update this mutation"
        target.write_text(text.replace(old, new, 1))
        broken = run()
        if broken.returncode == 0:
            return name, f"{test} still passes with the bug"
        # An assertion has to catch it, not a crash of the test itself.
        if not re.search(r"^FAILED \(failures=\d+\)$", broken.stderr, re.M):
            return name, "the test crashed instead of failing\n" + broken.stderr
        return name, None


with ThreadPoolExecutor(max_workers=4) as pool:
    results = list(pool.map(attempt, MUTATIONS))
for name, problem in results:
    print(f"{'caught' if problem is None else 'MISSED'}  {name}" + (f"\n{problem}" if problem else ""))
missed = sum(problem is not None for _, problem in results)
print(f"{len(results) - missed}/{len(results)} caught")
sys.exit(missed > 0)
