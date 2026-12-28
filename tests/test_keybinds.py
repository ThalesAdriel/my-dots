"""Presses the keys for real: keybinds.lua -> the script -> a fake backlight, a fake locker."""
import re
import shutil
import subprocess
import time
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

    def test_app_launcher_has_the_icons_of_the_theme(self):
        self.stub("pkill", "exit 1\n")
        self.stub("fuzzel", f'echo "$#$*" > "{self.tmp}/fuzzel"\n')
        theme = self.config / "hypr/hyprland/theme.lua"
        for text, expected in (('return {\n\ticon_theme = "My Icons",\n}\n', "1--icon-theme=My Icons"), ("return {}\n", "0"), (None, "0")):
            with self.subTest(text=text):
                theme.write_text(text) if text else theme.unlink()
                self.run_ok(["sh", "-c", self.binds["SUPER + space"]])
                self.assertEqual((self.tmp / "fuzzel").read_text().strip(), expected)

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

    def test_power_says_what_went_wrong(self):
        for name in ("systemctl", "loginctl"):
            self.stub(name, "echo Interactive authentication required >&2\nexit 1\n")
        for args, said in ((["poweroff"], ["Could not poweroff", "Interactive authentication required"]), (["dance"], ["Could not dance", "invalid action (use lock|suspend|poweroff|reboot|soft-reboot)"])):
            with self.subTest(args=args):
                (self.tmp / "notified").unlink(missing_ok=True)
                result = subprocess.run(["sh", str(HYPR / "scripts/power.sh"), *args], env=self.env(), text=True, capture_output=True, timeout=60)
                self.assertEqual(result.returncode, 1)
                self.assertEqual((self.tmp / "notified").read_text().splitlines()[-2:], said)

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

    def test_the_keys_of_the_bar_have_someone_listening(self):
        pressed = {command.removeprefix("global qsbar:") for command in self.binds.values() if command.startswith("global ")}
        listening = [name for file in (REPO / "qsbar").rglob("*.qml") for name in re.findall(r"(?:GlobalShortcut|Key) \{\n(?:\s+appid: \"qsbar\"\n)?\s+name: \"([\w-]+)\"", file.read_text())]
        self.assertEqual(sorted(pressed), sorted(listening))
        self.assertEqual(self.binds["XF86AudioRaiseVolume"], "global qsbar:volume-up")
        self.assertEqual(self.binds["XF86AudioLowerVolume"], "global qsbar:volume-down")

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


class TextRecognition(Sandbox):
    """Super + Shift + X with the real script and everything it calls faked, tesseract and the bar too."""

    def setUp(self):
        super().setUp()
        shutil.copytree(REPO / "hypr", self.config / "hypr")
        self.system, self.own = self.tmp / "tessdata", self.home / ".local/share/tessdata"
        for folder, codes in ((self.system, ["eng", "osd"]), (self.own, ["por", "jpn"])):
            folder.mkdir(parents=True)
            for code in codes:
                (folder / f"{code}.traineddata").touch()
        # Keeps what it is given, as the script deletes the files, and if the screen was still at the time.
        self.stub("qs", f"""shift 5
case "$1" in
  begin) echo eng+por ;;
  open) printf 'open %s|%s|%s\\n' "$2" "$(cat "$3")" "$([ -e "{self.tmp}/still" ] && [ ! -e "{self.tmp}/moving" ] && echo still)" >> "{self.tmp}/shown" ;;
  words) printf 'words %s\\n' "$(cat "$2")" >> "{self.tmp}/shown"; [ -z "$3" ] || cat "$3" >> "{self.tmp}/shown" ;;
esac
""")
        self.stub("hyprpicker", f'trap "touch {self.tmp}/moving; exit" TERM\nrm -f "{self.tmp}/moving"; touch "{self.tmp}/still"\nwhile sleep 0.02; do :; done\n')
        self.stub("slurp", "echo -10,20 300x40\n")
        self.stub("grim", 'echo "picture $2" > "$3"\n')
        self.stub("ffmpeg", 'while [ "$1" != -i ]; do shift; done; cat "${2#file:}"\n')
        self.stub("tesseract", f'echo "$@" > "{self.tmp}/asked"; ls "$4" >> "{self.tmp}/asked"; cat > "{self.tmp}/seen"; cp "{self.tmp}/text" "$2.txt"; cp "{self.tmp}/table" "$2.tsv"\n')
        self.stub("wl-copy", f'cat > "{self.tmp}/copied"\n')
        self.stub("notify-send", f'printf "%s\\n" "$@" >> "{self.tmp}/notified"\n')
        self.text = self.tmp / "text"
        self.text.write_text("Olá, <mundo> & cia\nsegunda           linha\n\n\n日本語 fim\n\n")
        words = [(1, "Olá,"), (1, "<mundo>"), (1, "&"), (1, "cia"), (2, "segunda"), (2, "linha"), (3, "日本"), (3, "語"), (3, "fim"), (4, " ")]
        table = ["level page_num block_num par_num line_num word_num left top width height conf text".split(), [1, 1, 0, 0, 0, 0, 0, 0, 1000, 100, -1, ""]]
        for place, (line, word) in enumerate(words):
            table += [[4, 1, 1, 1, line, 0, 0, 0, 1000, 20, -1, ""], [5, 1, 1, 1, line, 1, place * 100, line * 20, 50, 10, 96.5, word]]
        (self.tmp / "table").write_text("".join("\t".join(map(str, row)) + "\n" for row in table))

    def read(self, *args, code=0):
        """What was copied, what the notification said and what was given to the bar."""
        for name in ("copied", "notified", "seen", "shown"):
            (self.tmp / name).unlink(missing_ok=True)
        script = self.config / "hypr/hyprland/scripts/screenshot_text.sh"
        env = self.env(TESSDATA_PREFIX=str(self.system), TMPDIR=str(self.runtime), LC_ALL="C.UTF-8")
        result = subprocess.run([str(script), *args], env=env, text=True, capture_output=True, timeout=20)
        self.assertEqual((result.returncode, result.stderr), (code, ""))
        self.assertEqual(list(self.runtime.iterdir()), [], "something was left behind")
        if (self.tmp / "still").exists():
            time.sleep(0.1)
            self.assertTrue((self.tmp / "moving").exists(), "the screen is still frozen")
        copied, said, shown = ((self.tmp / name).read_text() if (self.tmp / name).exists() else None for name in ("copied", "notified", "shown"))
        return copied, said.splitlines()[2:] if said else [], shown.splitlines() if shown else []

    def close_bar(self):
        self.stub("qs", "exit 255\n")

    def languages(self):
        asked = (self.tmp / "asked").read_text().split()
        return asked[asked.index("-l") + 1], sorted(name for name in asked if name.endswith(".traineddata"))

    def test_shows_the_region_and_then_its_words(self):
        copied, said, shown = self.read()
        self.assertEqual((copied, said), (None, []))
        # Before the screen moves again, and with the empty line and the missing spaces of the text.
        self.assertEqual(shown, [
            "open -10,20 300x40|picture -10,20 300x40|still",
            "words picture -10,20 300x40",
            "0\t0\t0.2\t0.05\t0.1\tOlá,",
            "0\t0.1\t0.2\t0.05\t0.1\t <mundo>",
            "0\t0.2\t0.2\t0.05\t0.1\t &",
            "0\t0.3\t0.2\t0.05\t0.1\t cia",
            "1\t0.4\t0.4\t0.05\t0.1\tsegunda",
            "1\t0.5\t0.4\t0.05\t0.1\t linha",
            "3\t0.6\t0.6\t0.05\t0.1\t日本",
            "3\t0.7\t0.6\t0.05\t0.1\t語",
            "3\t0.8\t0.6\t0.05\t0.1\t fim",
        ])
        self.assertEqual((self.tmp / "seen").read_text(), "picture -10,20 300x40\n")
        # From the two folders at once, and only the ones that are on.
        self.assertEqual(self.languages(), ("eng+por", ["eng.traineddata", "por.traineddata"]))

    def test_copies_what_was_selected(self):
        copied, said, shown = self.read("--copy", "a <b> & c\n\n  d")
        self.assertEqual(copied, "a <b> & c\n\n  d")
        # The body of a notification is markup.
        self.assertEqual(said, ["Text copied", "a &lt;b> &amp; c    d"])
        self.assertEqual(shown, [])

    def test_copies_everything_with_the_bar_closed(self):
        self.close_bar()
        copied, said, _ = self.read()
        self.assertEqual(copied, "Olá, <mundo> & cia\nsegunda linha\n\n日本語 fim")
        self.assertEqual(said[0], "Text copied")
        # Every language that was downloaded.
        self.assertEqual(self.languages()[0], "eng+jpn+por")

    def test_esc_does_nothing(self):
        self.stub("slurp", "exit 1\n")
        self.assertEqual(self.read(), (None, [], []))

    def test_no_text_closes_and_leaves_the_clipboard_alone(self):
        self.text.write_text(" \n\n")
        copied, said, shown = self.read()
        self.assertEqual((copied, said, shown[1:]), (None, ["No text found"], ["words picture -10,20 300x40"]))
        self.close_bar()
        self.assertEqual(self.read(), (None, ["No text found"], []))

    def test_a_picture_that_cannot_be_read(self):
        # The one that fails first is the one after it is on the screen.
        for broken, shown in (("ffmpeg", 2), ("grim", 0)):
            with self.subTest(broken=broken):
                self.stub(broken, "exit 1\n")
                copied, said, given = self.read(code=1)
                self.assertEqual((copied, said, len(given)), (None, ["Could not read the text"], shown))

    def test_a_screenshot_already_taken(self):
        self.stub("slurp", "exit 1\n")
        shot = self.tmp / "a shot: 1.png"
        shot.write_text("saved picture\n")
        self.assertEqual(self.read(str(shot))[2][:2], ["open |saved picture|", "words saved picture"])
        self.assertEqual((self.tmp / "seen").read_text(), "saved picture\n")
        self.assertTrue(shot.exists())

    def test_no_language(self):
        # All of them off, or on and gone, says so before a region is asked for.
        self.stub("slurp", f'touch "{self.tmp}/selected"\n')
        for answer in ("", "deu"):
            with self.subTest(answer=answer):
                self.stub("qs", f"echo {answer}\n")
                self.assertEqual(self.read(code=1)[1][0], "No language to read with")
        self.assertFalse((self.tmp / "selected").exists())

    def test_without_tesseract(self):
        (self.bin / "tesseract").unlink()
        # Nothing but what the script needs to get there, as a real one may be installed.
        for name in ("env", "bash", "mktemp", "rm", "cat"):
            (self.bin / name).symlink_to(shutil.which(name))
        env = self.env
        self.env = lambda **extra: {**env(**extra), "PATH": str(self.bin)}
        self.assertEqual(self.read(code=1)[1][0], "tesseract is not installed")


if __name__ == "__main__":
    unittest.main()
