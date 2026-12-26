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


class TextRecognition(Sandbox):
    """Super + Shift + X with the real script and everything it calls faked, tesseract too."""

    def setUp(self):
        super().setUp()
        shutil.copytree(REPO / "hypr", self.config / "hypr")
        self.system, self.own = self.tmp / "tessdata", self.home / ".local/share/tessdata"
        for folder, codes in ((self.system, ["eng", "osd"]), (self.own, ["por", "jpn"])):
            folder.mkdir(parents=True)
            for code in codes:
                (folder / f"{code}.traineddata").touch()
        self.stub("qs", "echo eng+por\n")
        self.stub("hyprpicker", f'trap "touch {self.tmp}/moving; exit" TERM\nrm -f "{self.tmp}/moving"; touch "{self.tmp}/still"\nwhile sleep 0.02; do :; done\n')
        self.stub("slurp", "echo 10,20 300x40\n")
        self.stub("grim", 'echo "picture $2" > "$3"\n')
        self.stub("ffmpeg", 'while [ "$1" != -i ]; do shift; done; cat "${2#file:}"\n')
        self.stub("tesseract", f'echo "$@" > "{self.tmp}/asked"; ls "$4" >> "{self.tmp}/asked"; cat > "{self.tmp}/seen"; cat "{self.tmp}/text"\n')
        self.stub("wl-copy", f'cat > "{self.tmp}/copied"\n')
        self.stub("notify-send", f'printf "%s\\n" "$@" >> "{self.tmp}/notified"\n')
        self.text = self.tmp / "text"
        self.text.write_text("Olá, <mundo> & cia\nsegunda           linha\n\n")

    def read(self, *args, code=0):
        """What was copied and what the notification said."""
        for name in ("copied", "notified", "seen"):
            (self.tmp / name).unlink(missing_ok=True)
        script = self.config / "hypr/hyprland/scripts/screenshot_text.sh"
        env = self.env(TESSDATA_PREFIX=str(self.system), TMPDIR=str(self.runtime), LC_ALL="C.UTF-8")
        result = subprocess.run([str(script), *args], env=env, text=True, capture_output=True, timeout=20)
        self.assertEqual((result.returncode, result.stderr), (code, ""))
        self.assertEqual(list(self.runtime.iterdir()), [], "something was left behind")
        if (self.tmp / "still").exists():
            time.sleep(0.1)
            self.assertTrue((self.tmp / "moving").exists(), "the screen is still frozen")
        said = (self.tmp / "notified").read_text().splitlines()[2:] if (self.tmp / "notified").exists() else []
        return (self.tmp / "copied").read_text() if (self.tmp / "copied").exists() else None, said

    def languages(self):
        asked = (self.tmp / "asked").read_text().split()
        return asked[asked.index("-l") + 1], sorted(name for name in asked if name.endswith(".traineddata"))

    def test_copies_the_text_of_the_region(self):
        copied, said = self.read()
        self.assertEqual(copied, "Olá, <mundo> & cia\nsegunda linha")
        # The body of a notification is markup.
        self.assertEqual(said, ["Text copied", "Olá, &lt;mundo> &amp; cia segunda linha"])
        self.assertEqual((self.tmp / "seen").read_text(), "picture 10,20 300x40\n")
        # From the two folders at once, and only the ones that are on.
        self.assertEqual(self.languages(), ("eng+por", ["eng.traineddata", "por.traineddata"]))

    def test_esc_does_nothing(self):
        self.stub("slurp", "exit 1\n")
        self.assertEqual(self.read(), (None, []))

    def test_no_text_leaves_the_clipboard_alone(self):
        self.text.write_text(" \n\n")
        self.assertEqual(self.read(), (None, ["No text found"]))

    def test_a_picture_that_cannot_be_read(self):
        for broken in ("ffmpeg", "grim"):
            with self.subTest(broken=broken):
                self.stub(broken, "exit 1\n")
                self.assertEqual(self.read(code=1), (None, ["Could not read the text"]))

    def test_a_screenshot_already_taken(self):
        self.stub("slurp", "exit 1\n")
        shot = self.tmp / "a shot: 1.png"
        shot.write_text("saved picture\n")
        self.assertEqual(self.read(str(shot))[1][0], "Text copied")
        self.assertEqual((self.tmp / "seen").read_text(), "saved picture\n")
        self.assertTrue(shot.exists())

    def test_every_downloaded_one_with_the_bar_closed(self):
        self.stub("qs", "exit 255\n")
        self.read()
        self.assertEqual(self.languages()[0], "eng+jpn+por")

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
