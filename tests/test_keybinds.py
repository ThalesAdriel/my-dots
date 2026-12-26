"""Presses the keys for real: keybinds.lua -> the script -> a fake backlight, a fake locker."""
import re
import shutil
import unittest

from helpers import REPO, Sandbox

HYPR = REPO / "hypr/hyprland"


class Keybinds(Sandbox):
    def setUp(self):
        super().setUp()
        shutil.copytree(REPO / "hypr", self.config / "hypr")
        self.level = self.tmp / "level"
        self.level.write_text("50\n")
        self.stub(
            "brightnessctl",
            f"""level=$(cat "{self.level}")
case "$*" in
"-m set 10%+") level=$((level + 10)) ;;
"-m set 10%-") level=$((level - 10)) ;;
*) exit 1 ;;
esac
echo "$level" > "{self.level}"
echo "fake,backlight,$level,$level%,100"
""",
        )
        self.stub("notify-send", f'printf "%s\\n" "$@" >> "{self.tmp}/notified"\necho 1\n')
        out = self.run_ok(["lua", str(REPO / "tests/keybinds.lua"), str(HYPR / "keybinds.lua")])
        self.pairs = [line.split("\t", 1) for line in out.splitlines()]
        self.binds = dict(self.pairs)

    def press(self, key):
        self.run_ok(["sh", "-c", self.binds[key]])
        return int(self.level.read_text())

    def invert(self, value):
        self.write("hypr/hyprland/input.lua", f'-- qsbar-input: {{"kb_layout":"br","invert_brightness_keys":{value}}}\n')

    def test_default_direction(self):
        self.assertEqual(self.press("XF86MonBrightnessUp"), 60)
        self.assertEqual(self.press("XF86MonBrightnessDown"), 50)

    def test_inverted_direction(self):
        self.invert("true")
        self.assertEqual(self.press("XF86MonBrightnessUp"), 40)
        self.assertEqual(self.press("XF86MonBrightnessDown"), 50)

    def test_option_applies_on_the_next_press(self):
        self.assertEqual(self.press("XF86MonBrightnessUp"), 60)
        self.invert("true")
        self.assertEqual(self.press("XF86MonBrightnessUp"), 50)
        self.invert("false")
        self.assertEqual(self.press("XF86MonBrightnessUp"), 60)

    def test_input_lua_from_before_the_option(self):
        self.write("hypr/hyprland/input.lua", '-- qsbar-input: {"kb_layout":"br"}\n')
        self.assertEqual(self.press("XF86MonBrightnessUp"), 60)

    def test_inc_and_dec_ignore_the_option(self):
        self.invert("true")
        script = str(self.config / "hypr/hyprland/scripts/brightness.sh")
        self.run_ok([script, "--inc"])
        self.assertEqual(self.level.read_text(), "60\n")
        self.run_ok([script, "--dec"])
        self.assertEqual(self.level.read_text(), "50\n")

    def test_notification_shows_the_new_level(self):
        self.press("XF86MonBrightnessUp")
        self.assertIn("Brightness: 60%", (self.tmp / "notified").read_text())

    def test_lock_with_and_without_hypridle(self):
        log = self.tmp / "locked"
        self.write("quicklock/quicklock", f'echo quicklock >> "{log}"\n')
        self.stub("loginctl", f'echo "$*" >> "{log}"\n')
        for running, expected in (("true", "lock-session\n"), ("false", "quicklock\n")):
            with self.subTest(hypridle=running):
                log.unlink(missing_ok=True)
                self.stub("pgrep", f'[ "$*" = "-x hypridle" ] && {running}\n')
                self.run_ok(["sh", "-c", self.binds["SUPER + L"]])
                self.assertEqual(log.read_text(), expected)

    def test_no_combo_is_bound_twice(self):
        combos = [combo.lower().replace(" ", "") for combo, _ in self.pairs]
        self.assertGreater(len(combos), 50)
        self.assertEqual(sorted(combos), sorted(set(combos)))

    def test_every_script_exists(self):
        scripts = set(re.findall(r"scripts/([\w.-]+\.sh)", "\n".join(self.binds.values())))
        self.assertIn("brightness.sh", scripts)
        for name in scripts:
            self.assertTrue((HYPR / "scripts" / name).is_file(), name)
        # screenshot.sh has no +x in git; install.sh marks it, and tests/e2e.sh checks that.


class Switcher(Sandbox):
    """Alt+Tab. In every list the first window is the one in use."""

    def hold(self, keys, windows="a1@M1 b1@M2 a2@M1 a3@M1", monitor="M1"):
        out = self.run_ok(["lua", str(REPO / "tests/switcher.lua"), str(HYPR / "keybinds.lua"), monitor, windows, keys])
        return [line.replace("focus address:0x", "focus ").replace("event qsbar-switcher", "draw").replace("0x", "") for line in out.splitlines()]

    def test_a_quick_press_goes_to_the_last_one_and_draws_nothing(self):
        self.assertEqual(self.hold("tab release wait"), ["focus a2"])

    def test_only_the_windows_of_the_monitor_in_use(self):
        self.assertEqual(self.hold("tab wait tab tab release"), ["draw 1 a1 a2 a3", "draw 2 a1 a2 a3", "draw 0 a1 a2 a3", "draw", "focus a1"])
        # Nothing is in use on this monitor, so the first press goes to the most recent one.
        self.assertEqual(self.hold("tab release", "a1@M1 b1@M2 b2@M2", "M2"), ["focus b1"])

    def test_shift_goes_back(self):
        self.assertEqual(self.hold("back release"), ["focus a3"])
        self.assertEqual(self.hold("tab tab back release"), ["focus a2"])

    def test_scratchpad_out_of_sight_is_left_out(self):
        self.assertEqual(self.hold("tab release", "a1@M1 ~s1@M1 a2@M1"), ["focus a2"])

    def test_alt_alone_and_an_empty_monitor_do_nothing(self):
        self.assertEqual(self.hold("release"), [])
        self.assertEqual(self.hold("tab wait release", "a1@M1", "M2"), [])

    def test_each_time_starts_over(self):
        self.assertEqual(self.hold("tab tab release tab release"), ["focus a3", "focus a2"])


if __name__ == "__main__":
    unittest.main()
