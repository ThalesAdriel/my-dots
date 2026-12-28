"""Runs the real install.sh against a throwaway $HOME; only the root-side commands are faked."""
import json
import os
import re
import shutil
import subprocess
import time
import unittest
from pathlib import Path

from helpers import REPO, Sandbox

MINE = "my own content\n"

PERSONAL = [
    "GIMP/2.10/gimprc",
    "GIMP/3.0/plug-ins/mine.py",
    "fish/functions/mine.fish",
    "fish/conf.d/mine.fish",
    "hypr/hyprland/input.lua",
    "hypr/hyprland/mine.lua",
    "kitty/mine.conf",
    "mpv/input.conf",
    "vis/plugins/mine.lua",
    "wallpapers/mine.jpg",
    "some-other-app/config",
]

# Shipped by the repo, but --update has to leave my version alone.
PRESERVED = [
    "hypr/hyprland/theme.lua",
    "hypr/hyprland/monitors.lua",
    "hypr/hyprland/gaming.lua",
    "hypr/hyprland/autostart.lua",
    "hypr/hypridle.conf",
    "quicklock/quicklock.json",
    "quickgreet/quickgreet.json",
    "fish/fish_variables",
    "xsettingsd/xsettingsd.conf",
    "starship.toml",
    "pavucontrol.ini",
]

STALE = ["qsbar/modules/Old.qml", "quicklock/ui/Old.qml", "quickgreet/ui/Old.qml"]


class InstallTest(Sandbox):
    def setUp(self):
        super().setUp()
        self.greetd = self.tmp / "greetd.toml"
        self.stub("sudo", f'[ "$1" = tee ] && exec cat > "{self.greetd}"\nexit 0\n')
        self.stub("id", 'case "$1" in -u) echo 1000 ;; -un | -gn) echo me ;; esac\n')
        self.vconsole = self.tmp / "vconsole.conf"
        self.vconsole.write_text("KEYMAP=br-abnt2\n")
        self.greeter = self.tmp / "quickgreet"
        self.greeter.mkdir()
        for name in ("pacman", "install", "Hyprland", "qs"):
            self.stub(name, "exit 0\n")

    def install(self, mode):
        return self.run_all(mode).stdout

    def run_all(self, *args):
        return self.run_ok_full(["sh", str(REPO / "install.sh"), *args], input="y\ny\n")

    def fill(self, paths):
        for path in paths:
            self.write(path, MINE)

    def assert_mine(self, paths):
        for path in paths:
            with self.subTest(path=path):
                file = self.config / path
                self.assertTrue(file.exists(), f"{path} was deleted")
                self.assertEqual(file.read_text(), MINE, f"{path} was overwritten")

    def backup(self):
        found = list(self.home.glob(".config_backup_*"))
        self.assertEqual(len(found), 1)
        return found[0]


    def env(self, **extra):
        return super().env(**{"QUICKGREET_DIR": str(self.tmp / "quickgreet"), "VCONSOLE_CONF": str(self.vconsole), **extra})


class Update(InstallTest):
    def test_keeps_personal_files(self):
        self.fill(PERSONAL)
        self.install("--update")
        self.assert_mine(PERSONAL)

    def test_keeps_local_configs(self):
        self.fill(PRESERVED)
        self.install("--update")
        self.assert_mine(PRESERVED)

    def test_refreshes_the_rest_and_backs_it_up(self):
        shipped = ["kitty/kitty.conf", "mpv/mpv.conf", "hypr/hyprland/keybinds.lua", "qsbar/shell.qml"]
        self.fill(shipped)
        self.install("--update")
        for path in shipped:
            self.assertEqual((self.config / path).read_bytes(), (REPO / path).read_bytes(), path)
            copy = self.home / ".config_backup_update" / path
            self.assertTrue(copy.is_file(), f"{path} is not in the backup")
            self.assertEqual(copy.read_text(), MINE)
        self.assertEqual(self.backup().stat().st_mode & 0o777, 0o700)

    def test_only_the_last_backup_is_kept(self):
        self.fill(["kitty/kitty.conf"])
        self.install("--update")
        self.write("mpv/mpv.conf", "second\n")
        self.install("--update")
        files = [str(p.relative_to(self.backup())) for p in self.backup().rglob("*") if p.is_file()]
        self.assertEqual(files, ["mpv/mpv.conf"])

    def test_an_update_that_replaces_nothing_keeps_the_previous_backup(self):
        self.fill(["kitty/kitty.conf"])
        self.install("--update")
        self.install("--update")
        self.assertEqual((self.backup() / "kitty/kitty.conf").read_text(), MINE)

    def test_same_content_with_another_date_is_not_backed_up(self):
        self.install("--update")
        for path in self.config.rglob("*"):
            os.utime(path, (1, 1))
        self.install("--update")
        self.assertEqual(list(self.home.glob(".config_backup_*")), [])

    def test_a_failed_update_keeps_both_backups(self):
        self.fill(["fish/config.fish"])
        self.install("--update")
        self.fill(["fish/config.fish", "kitty/kitty.conf"])
        # Fails halfway, on the kitty folder, after fish was already replaced.
        self.stub("rsync", 'case "$*" in */kitty/) exit 23 ;; esac\nexec /usr/bin/rsync "$@"\n')
        result = subprocess.run(["sh", str(REPO / "install.sh"), "--update"], env=self.env(), capture_output=True, timeout=60)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual((self.home / ".config_backup_update/fish/config.fish").read_text(), MINE)
        self.assertEqual((self.home / ".config_backup_update.partial/fish/config.fish").read_text(), MINE)
        (self.bin / "rsync").unlink()
        self.install("--update")
        for path in ("fish/config.fish", "kitty/kitty.conf"):
            self.assertEqual((self.backup() / path).read_text(), MINE, path)

    def test_cleans_stale_files_only_in_owned_folders(self):
        self.fill(STALE)
        self.install("--update")
        for path in STALE:
            self.assertFalse((self.config / path).exists(), path)

    def test_running_twice_changes_nothing(self):
        def snapshot():
            return {p: (p.read_bytes(), p.stat().st_mode) for p in self.config.rglob("*") if p.is_file()}

        self.install("--update")
        first = snapshot()
        self.install("--update")
        self.assertEqual(first, snapshot())


class Config(InstallTest):
    def test_empty_home_gets_everything(self):
        self.install("--config")
        for path in PRESERVED + ["qsbar/shell.qml", "vis/visrc.lua"]:
            self.assertTrue((self.config / path).is_file(), f"{path} was not installed")
            self.assertEqual((self.config / path).read_bytes(), (REPO / path).read_bytes(), path)
        self.assertEqual(list(self.home.glob(".config_backup_*")), [], "nothing was replaced")

    def test_keeps_personal_files(self):
        self.fill(PERSONAL)
        self.install("--config")
        self.assert_mine(PERSONAL)

    def test_everything_replaced_or_removed_is_in_the_backup(self):
        touched = PRESERVED + STALE + ["kitty/kitty.conf"]
        self.fill(touched)
        self.install("--config")
        backup = self.backup()
        self.assertEqual(backup.stat().st_mode & 0o777, 0o700)
        for path in touched:
            with self.subTest(path=path):
                self.assertTrue((backup / path).is_file(), f"{path} is not in the backup")
                self.assertEqual((backup / path).read_text(), MINE)
        for path in PRESERVED:
            self.assertEqual((self.config / path).read_bytes(), (REPO / path).read_bytes(), path)

    def test_only_scripts_are_executable(self):
        self.install("--config")
        for path in ("quicklock/quicklock", "quickgreet/quickgreet", "hypr/hyprland/scripts/brightness.sh"):
            self.assertEqual((self.config / path).stat().st_mode & 0o777, 0o755, path)
        for path in ("starship.toml", "pavucontrol.ini", "qsbar/shell.qml"):
            self.assertEqual((self.config / path).stat().st_mode & 0o777, 0o644, path)

    def test_repo_only_folders_stay_out(self):
        self.install("--config")
        for name in ("tests", "screenshots", ".github", ".git", "install.sh", "README.md"):
            self.assertFalse((self.config / name).exists(), name)


BAR = """
import os, signal, sys, time
log, pid = sys.argv[1:]

def close(*_):
    print("close", file=open(log, "a"))
    time.sleep(0.3)
    os.remove(pid)
    os._exit(0)

signal.signal(signal.SIGTERM, close)
print(os.getpid(), file=open(pid, "w"), flush=True)
time.sleep(60)
"""


class RunningDesktop(InstallTest):
    """Whoever updates has the old version open, and has to end up with the keys and the bar of the new one."""

    KEYS = "hypr/hyprland/keybinds.lua"

    def setUp(self):
        super().setUp()
        self.log = self.tmp / "log"
        self.open = self.tmp / "bar-open"
        self.open_bar()
        self.stub("hyprctl", f'''case "$*" in
instances) printf 'instance one_1:\\n\\ttime: 1\\n\\tpid: 1\\n\\twl socket: wayland-1\\n\\n' ;;
"-i one_1 reload") echo "reload $(head -c 10 "{self.config / self.KEYS}")" >> "{self.log}" ;;
"-i one_1 dispatch "*) [ -e "{self.open}" ] && echo "two bars" >> "{self.log}"; echo "$4" >> "{self.log}" ;;
*) echo "unexpected $*" >> "{self.log}" ;;
esac
''')
        self.stub("qs", f'''[ "$*" = "list -p {self.config}/qsbar/shell.qml --any-display" ] || {{ echo "unexpected qs $*" >> "{self.log}"; exit; }}
if [ -e "{self.open}" ]; then printf 'Instance abc:\\n  Process ID: %s\\n  Shell ID: 1\\n' "$(cat "{self.open}")"; else echo "No running instances"; fi
''')
        self.write(self.KEYS, MINE)

    def open_bar(self):
        """Something that takes a moment to close, like the real one."""
        bar = subprocess.Popen(["python3", "-c", BAR, str(self.log), str(self.open)])
        self.addCleanup(bar.wait)
        self.addCleanup(bar.kill)
        while not self.open.exists() or not self.open.read_text():
            time.sleep(0.02)

    def happened(self):
        return self.log.read_text().splitlines() if self.log.exists() else []

    def expected(self, keys):
        return [f"reload {keys[:10]}", "close", f"hl.dsp.exec_cmd([[{self.config}/qsbar/qsbar]])"]

    def test_the_new_keys_and_the_new_bar(self):
        for mode in ("--update", "--config"):
            with self.subTest(mode=mode):
                self.write(self.KEYS, MINE)
                self.log.unlink(missing_ok=True)
                if not self.open.exists():
                    self.open_bar()
                self.install(mode)
                self.assertEqual(self.happened(), self.expected((REPO / self.KEYS).read_text()))

    def test_restore_too(self):
        self.install("--update")
        self.log.unlink()
        self.open_bar()
        self.run_ok(["sh", str(REPO / "install.sh"), "--restore"], input="1\n")
        self.assertEqual(self.happened(), self.expected(MINE))

    def test_a_closed_bar_stays_closed(self):
        self.open.unlink()
        self.install("--update")
        self.assertEqual(self.happened(), self.expected((REPO / self.KEYS).read_text())[:1])

    def test_dry_run_touches_nothing(self):
        self.install("--dry-run")
        self.assertEqual(self.happened(), [])

    def test_what_opens_the_bar(self):
        self.install("--config")
        self.stub("qs", 'echo "$@"; env\n')
        out = self.run_ok([str(self.config / "qsbar/qsbar")])
        self.assertTrue(out.startswith(f"-p {self.config}/qsbar/shell.qml\n"), out)
        self.assertRegex(out, r"(?m)^MALLOC_CONF=.*thp:never")
        self.assertIn('hl.exec_cmd(home .. "/.config/qsbar/qsbar")', (REPO / "hypr/hyprland/execs.lua").read_text())


class Restore(InstallTest):
    def restore(self, answer="1\n"):
        return self.run_ok(["sh", str(REPO / "install.sh"), "--restore"], input=answer)

    def refused(self, answer):
        result = subprocess.run(["sh", str(REPO / "install.sh"), "--restore"], env=self.env(), input=answer, capture_output=True, text=True, timeout=60)
        self.assertNotEqual(result.returncode, 0)
        return result.stderr

    def files(self, root):
        return {str(p.relative_to(root)): (p.read_bytes(), p.stat().st_mode) for p in root.rglob("*") if p.is_file()}

    def check_it_undoes(self, mode):
        mine = PERSONAL + PRESERVED + STALE + ["kitty/kitty.conf", "hypr/hyprland/scripts/brightness.sh"]
        self.fill(mine)
        (self.config / "hypr/hyprland/scripts/brightness.sh").chmod(0o755)
        before = self.files(self.config)
        self.install(mode)
        installed = self.files(self.config)
        self.assertNotEqual({p: installed.get(p) for p in before}, before)
        self.restore()
        after = self.files(self.config)
        self.assertEqual({p: after[p] for p in before}, before)
        self.assertEqual({p: after[p] for p in installed.keys() - before.keys()}, {p: installed[p] for p in installed.keys() - before.keys()})
        return before, installed

    def test_undoes_an_update(self):
        self.check_it_undoes("--update")

    def test_undoes_an_install_and_can_be_undone(self):
        _, installed = self.check_it_undoes("--config")
        self.restore()
        after = self.files(self.config)
        self.assertEqual({p: after[p] for p in installed}, installed)

    def test_folder_permissions_stay(self):
        self.fill(["kitty/kitty.conf"])
        folders = [self.config, self.config / "kitty"]
        for folder in folders:
            folder.chmod(0o750)
        self.install("--update")
        before = [f.stat().st_mode for f in folders]
        backup = self.backup()
        (backup / "kitty").chmod(0o700)
        self.restore()
        self.assertEqual([f.stat().st_mode for f in folders], before)

    def test_restores_the_one_i_picked(self):
        for name, age in ((".config_backup_20260101_000000", 300), (".config_backup_update", 100), (".config_backup_20260201_000000", 200)):
            file = self.home / name / "kitty/my kitty.conf"
            file.parent.mkdir(parents=True)
            file.write_text(name)
            os.utime(self.home / name, (1_700_000_000 - age,) * 2)
        out = self.restore("2\n")
        self.assertEqual(re.findall(r"^\d\) .*  (\S+)  \(1 files\)$", out, re.M), [".config_backup_update", ".config_backup_20260201_000000", ".config_backup_20260101_000000"])
        self.assertEqual((self.config / "kitty/my kitty.conf").read_text(), ".config_backup_20260201_000000")

    def test_nothing_changes_without_a_valid_answer(self):
        self.fill(["kitty/kitty.conf"])
        self.assertIn("no backup", self.refused("1\n"))
        self.install("--update")
        before = self.files(self.home)
        for answer in ("", "\n", "0\n", "2\n", "-1\n", "x\n", "1 1\n"):
            with self.subTest(answer=answer):
                self.refused(answer)
                self.assertEqual(self.files(self.home), before)

    def test_restoring_twice_leaves_no_empty_backup(self):
        self.fill(["kitty/kitty.conf"])
        self.install("--update")
        shutil.copy(self.home / ".config_backup_update/kitty/kitty.conf", self.config / "kitty/kitty.conf")
        self.restore()
        self.assertEqual(self.backup().name, ".config_backup_update")


class Packages(InstallTest):
    def asked(self, repositories):
        self.stub("sudo", f'[ "$1" = pacman ] && echo "$@" >> "{self.tmp}/asked"\nexit 0\n')
        self.stub("pacman-conf", f"printf '%s\\n' {repositories}\n")
        for name in ("flatpak", "gsettings", "xdg-user-dirs-update", "systemctl"):
            self.stub(name, "exit 0\n")
        result = self.run_all("--apps")
        return (self.tmp / "asked").read_text().split(), result.stderr

    def test_steam_is_skipped_without_multilib(self):
        packages, warning = self.asked("core extra")
        self.assertNotIn("steam", packages)
        self.assertIn("hyprland", packages)
        self.assertIn("multilib is disabled", warning)
        self.assertNotIn("multilib", packages, "the warning leaked into the package list")

    def test_steam_is_installed_with_multilib(self):
        packages, warning = self.asked("core extra multilib")
        self.assertIn("steam", packages)
        self.assertEqual(warning, "")


class DryRun(InstallTest):
    def tree(self):
        return {p.relative_to(self.home): p.read_bytes() if p.is_file() else None for p in self.home.rglob("*")}

    def preview(self, *args):
        before = self.tree()
        out = self.run_all("--dry-run", *args).stdout
        self.assertEqual(self.tree(), before, "--dry-run changed something")
        found = {"new": set(), "replace": set(), "delete": set()}
        for action, path in re.findall(r"^  (new|replace|delete) +(.+)$", out, re.M):
            found[action].add(path)
        return found

    def check_against_the_real_run(self, mode):
        """What it announces has to be exactly what the real run then does."""
        self.fill(PERSONAL + PRESERVED + STALE + ["kitty/kitty.conf"])
        shutil.copy(REPO / "LICENSE", self.config / "mpv/mpv.conf")
        (self.config / "vis").mkdir(exist_ok=True)
        shutil.copy(REPO / "vis/visrc.lua", self.config / "vis/visrc.lua")
        announced = self.preview(mode)
        files = lambda: {str(p.relative_to(self.config)): p.read_bytes() for p in self.config.rglob("*") if p.is_file()}
        before = files()
        self.install(mode)
        after = files()
        self.assertEqual(announced["new"], after.keys() - before.keys())
        self.assertEqual(announced["delete"], before.keys() - after.keys())
        self.assertEqual(announced["replace"], {p for p in before.keys() & after.keys() if before[p] != after[p]})
        self.assertEqual(announced["delete"], set(STALE))
        self.assertIn("kitty/kitty.conf", announced["replace"])
        self.assertNotIn("vis/visrc.lua", announced["replace"])

    def test_update(self):
        self.check_against_the_real_run("--update")

    def test_config(self):
        self.check_against_the_real_run("--config")

    def test_update_is_the_default(self):
        self.fill(PRESERVED + STALE)
        self.assertEqual(self.preview(), self.preview("--update"))

    def test_without_a_config_folder(self):
        self.config.rmdir()
        found = self.preview()
        self.assertIn("starship.toml", found["new"])
        self.assertIn("qsbar/shell.qml", found["new"])
        self.assertFalse(self.config.exists())

    def test_nothing_to_do(self):
        self.install("--update")
        self.assertEqual(self.preview(), {"new": set(), "replace": set(), "delete": set()})

    def test_other_options_are_refused(self):
        result = subprocess.run(["sh", str(REPO / "install.sh"), "--dry-run", "--full"], env=self.env(), capture_output=True, text=True, timeout=60)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("only works with", result.stderr)
        self.assertEqual(self.tree(), {Path(".config"): None})


class Theme(InstallTest):
    def setUp(self):
        super().setUp()
        self.icons = self.home / ".local/share/icons"
        self.commit = re.search(r"^THEME_COMMIT=(\w+)$", (REPO / "install.sh").read_text(), re.M).group(1)
        self.fake_git(self.commit)
        for name in ("gtk-update-icon-cache", "gsettings", "flatpak", "systemctl", "xdg-user-dirs-update"):
            self.stub(name, f'echo "{name} $*" >> "{self.tmp}/calls"\n')

    def fake_git(self, commit):
        """`git clone` leaves a theme whose install.sh only writes down how it was called."""
        self.stub("git", f"""case "$*" in
*rev-parse*) echo {commit} ;;
*clone*) for last; do :; done; mkdir -p "$last"; echo 'echo "$*" > "{self.tmp}/theme-args"' > "$last/install.sh" ;;
esac
""")

    def test_installs_the_red_variant_and_turns_it_on(self):
        self.install("--update")
        before = (self.config / "hypr/hyprland/theme.lua").read_text()
        self.install("--theme")
        self.assertEqual((self.tmp / "theme-args").read_text(), f"--dest {self.icons} --theme red --alternative\n")
        after = (self.config / "hypr/hyprland/theme.lua").read_text()
        self.assertEqual(after, before.replace('icon_theme = "Adwaita"', 'icon_theme = "WhiteSur-red-dark"'))
        self.assertNotEqual(after, before)
        self.assertIn('Net/IconThemeName "WhiteSur-red-dark"\n', (self.config / "xsettingsd/xsettingsd.conf").read_text())
        self.assertIn("icon-theme WhiteSur-red-dark", (self.tmp / "calls").read_text())

    def test_alternative_icons_unless_i_say_no(self):
        self.install("--update")
        for answer, extra in (("", " --alternative"), ("\n", " --alternative"), ("y\n", " --alternative"), ("n\n", ""), ("No\n", "")):
            for args, before in ((["--theme"], ""), ([], "7\n"), (["--full"], "y\nn\ny\n")):
                with self.subTest(answer=answer, args=args):
                    (self.tmp / "theme-args").unlink(missing_ok=True)
                    self.run_ok(["sh", str(REPO / "install.sh"), *args], input=before + answer)
                    self.assertEqual((self.tmp / "theme-args").read_text(), f"--dest {self.icons} --theme red{extra}\n")

    def test_update_keeps_it(self):
        self.install("--update")
        self.install("--theme")
        self.install("--update")
        self.assertIn('"WhiteSur-red-dark"', (self.config / "hypr/hyprland/theme.lua").read_text())

    def test_another_commit_is_refused(self):
        self.fake_git("0" * 40)
        self.install("--update")
        result = subprocess.run(["sh", str(REPO / "install.sh"), "--theme"], env=self.env(), input="", capture_output=True, text=True, timeout=60)
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse((self.tmp / "theme-args").exists(), "the script of an unknown commit ran")
        self.assertIn('"Adwaita"', (self.config / "hypr/hyprland/theme.lua").read_text())

    def full(self, theme):
        return self.run_ok(["sh", str(REPO / "install.sh"), "--full"], input=f"y\nn\n{theme}\n")

    def test_full_asks_first(self):
        self.full("n")
        self.assertFalse((self.tmp / "theme-args").exists())
        self.full("y")
        self.assertTrue((self.tmp / "theme-args").exists())
        self.assertIn('"WhiteSur-red-dark"', (self.config / "hypr/hyprland/theme.lua").read_text())

    def test_full_goes_on_when_the_theme_fails(self):
        self.fake_git("0" * 40)
        out = self.full("y")
        self.assertIn("going on without it", out)
        self.assertIn("DONE!", out)
        self.assertTrue(self.greetd.exists())


class GreeterKeyboard(InstallTest):
    def layout(self):
        self.install("--config")
        text = self.greetd.read_text()
        match = re.search(r"QUICKGREET_KB_LAYOUT=(\S*) QUICKGREET_KB_VARIANT=(\S*) Hyprland ", text)
        self.assertIsNotNone(match, text)
        # The saved file wins over the command line, so both have to say the same.
        used = self.run_ok(["lua", str(REPO / "tests/greeter.lua"), str(REPO / "quickgreet/hyprland.lua")])
        self.assertEqual(tuple(used.rstrip("\n").split("|")), match.groups())
        return match.groups()

    def input_lua(self, layout, variant):
        self.write(
            "hypr/hyprland/input.lua",
            f'hl.config({{\n\tinput = {{\n\t\tkb_layout = "{layout}",\n\t\tkb_variant = "{variant}",\n\t}},\n}})\n',
        )

    def test_defaults_to_general_lua(self):
        self.assertEqual(self.layout(), ("br", "abnt2"))
        self.assertFalse((self.config / "hypr/hyprland/input.lua").exists(), "there was nothing to save")

    def test_input_lua_wins(self):
        self.input_lua("de", "neo")
        self.assertEqual(self.layout(), ("de", "neo"))

    def test_empty_variant_does_not_fall_back_to_abnt2(self):
        self.input_lua("us", "")
        self.assertEqual(self.layout(), ("us", ""))

    def test_multiple_layouts(self):
        self.input_lua("us,br", ",abnt2")
        self.assertEqual(self.layout(), ("us,br", ",abnt2"))

    def test_a_new_install_replaces_an_old_saved_layout(self):
        (self.greeter / "keyboard").write_text("layout=fr\nvariant=\n")
        self.input_lua("de", "neo")
        self.assertEqual(self.layout(), ("de", "neo"))

    def test_input_lua_without_a_layout_is_ignored(self):
        self.write("hypr/hyprland/input.lua", "hl.config({ input = { sensitivity = 0 } })\n")
        self.assertEqual(self.layout(), ("br", "abnt2"))

    def pick(self, vconsole, answer="", option="--config"):
        """What the login screen and input.lua end up with."""
        saved = self.config / "hypr/hyprland/input.lua"
        saved.unlink(missing_ok=True)
        self.vconsole.write_text(vconsole)
        questions = {"--config": "y\n", "--full": "y\nn\nn\n"}[option]
        self.run_ok(["sh", str(REPO / "install.sh"), option], input=questions + answer)
        login = re.search(r"QUICKGREET_KB_LAYOUT=(\S*) QUICKGREET_KB_VARIANT=(\S*) Hyprland ", self.greetd.read_text()).groups()
        if not saved.exists():
            return login, None
        self.run_ok(["luac", "-p", str(saved)])
        state = json.loads(re.search(r"^-- qsbar-input: (.*)$", saved.read_text(), re.M).group(1))
        self.assertEqual(login, (state["kb_layout"], state["kb_variant"]))
        self.assertIn(f'\tkb_layout = "{login[0]}",\n\t\tkb_variant = "{login[1]}",', saved.read_text())
        return login, state

    def test_comes_from_the_system(self):
        for vconsole, expected in (
            ("KEYMAP=us\n", ("us", "")),
            ("", ("us", "")),
            ("KEYMAP=de-latin1-nodeadkeys\n", ("de", "nodeadkeys")),
            ("KEYMAP=us-acentos\n", ("us", "intl")),
            ('KEYMAP="fr"\n', ("fr", "")),
            ("KEYMAP=us\nXKBLAYOUT=pt\n", ("pt", "")),
            ("KEYMAP=us\nXKBLAYOUT=us,br\nXKBVARIANT=,abnt2\n", ("us,br", ",abnt2")),
            ("KEYMAP=not-a-keymap\n", ("us", "")),
        ):
            with self.subTest(vconsole=vconsole):
                login, state = self.pick(vconsole, "\n")
                self.assertEqual(login, expected)
                self.assertIsNotNone(state)

    def test_brazilian_systems_keep_general_lua(self):
        for vconsole in ("KEYMAP=br-abnt2\n", "KEYMAP=br-abnt2\nXKBLAYOUT=br\nXKBMODEL=abnt2\n"):
            self.assertEqual(self.pick(vconsole, "\n"), (("br", "abnt2"), None))

    def test_full_asks_too(self):
        for name in ("flatpak", "gsettings", "xdg-user-dirs-update", "systemctl"):
            self.stub(name, "exit 0\n")
        self.assertEqual(self.pick("KEYMAP=us\n", "de neo\n", "--full")[0], ("de", "neo"))

    def test_my_answer_wins(self):
        self.stub("xkbcli", 'case "$*" in *nothing*) exit 1 ;; esac\n')
        for answer, expected in (
            ("us intl\n", ("us", "intl")),
            ("de\n", ("de", "")),
            ("y\n", ("fr", "")),
            ("nothing\nde neo\n", ("de", "neo")),
            ("nothing\nnothing\nnothing\nnothing\n", ("fr", "")),
            ('us";os.exit()\n', ("fr", "")),
            ("nothing", ("fr", "")),
        ):
            with self.subTest(answer=answer):
                self.assertEqual(self.pick("KEYMAP=fr\n", answer)[0], expected)

    def test_never_changes_the_one_picked_in_settings(self):
        self.vconsole.write_text("KEYMAP=fr\n")
        self.input_lua("de", "neo")
        before = (self.config / "hypr/hyprland/input.lua").read_text()
        self.assertEqual(self.layout(), ("de", "neo"))
        self.install("--update")
        self.assertEqual((self.config / "hypr/hyprland/input.lua").read_text(), before)

    def test_update_does_not_ask(self):
        self.vconsole.write_text("KEYMAP=fr\n")
        self.assertNotIn("Keyboard for", self.install("--update"))
        self.assertFalse((self.config / "hypr/hyprland/input.lua").exists())


class Check(InstallTest):
    def setUp(self):
        super().setUp()
        self.missing = self.tmp / "missing"
        self.missing.write_text("")
        self.disabled = self.tmp / "disabled"
        self.disabled.write_text("")
        self.verdict = self.tmp / "verdict"
        self.verdict.write_text("config ok\n")
        self.stub("pacman", f'[ "$1" = -T ] || {{ echo "$*" >> "{self.tmp}/changed"; exit; }}\nshift\nfor p; do grep -x "$p" "{self.missing}"; done\nexit 0\n')
        self.stub("pacman-conf", "echo multilib\n")
        self.stub("flatpak", f'[ "$1" = info ] && ! grep -qx "$2" "{self.missing}"\n')
        self.stub("systemctl", f'[ "$1" = is-enabled ] && ! grep -qx "$2" "{self.disabled}"\n')
        self.stub("Hyprland", f'cat "{self.verdict}"\n')
        self.install("--update")
        self.stub("sudo", f'echo "$*" >> "{self.tmp}/changed"\n')

    def check(self):
        before = {p: p.read_bytes() for p in self.home.rglob("*") if p.is_file()}
        result = subprocess.run(["sh", str(REPO / "install.sh"), "--check"], env=self.env(), capture_output=True, text=True, timeout=60)
        self.assertEqual({p: p.read_bytes() for p in self.home.rglob("*") if p.is_file()}, before)
        self.assertFalse((self.tmp / "changed").exists(), "--check changed something")
        # The login screen lives in /usr/share, so e2e.sh is what checks it.
        lines = [l for l in result.stdout.splitlines() if "login screen" not in l and "greetd" not in l]
        return result.returncode, "\n".join(l for l in lines if not l.startswith("ok "))

    def test_nothing_wrong(self):
        self.assertEqual(self.check()[1], "Nothing to fix.")

    def test_desktop_package_missing_fails(self):
        self.missing.write_text("quickshell\nrtkit\n")
        code, out = self.check()
        self.assertEqual(code, 1)
        self.assertNotIn("apps and fonts", out)
        self.assertIn("FAIL  desktop packages missing, run: sudo pacman -S --needed quickshell rtkit\n", out)

    def test_app_missing_only_warns(self):
        self.missing.write_text("steam\ncom.dec05eba.gpu_screen_recorder\n")
        out = self.check()[1]
        self.assertIn("warn  apps and fonts missing, run: sudo pacman -S --needed steam\n", out)
        self.assertIn("run: flatpak install flathub com.dec05eba.gpu_screen_recorder\n", out)
        self.assertNotIn("FAIL", out)

    def test_disabled_service(self):
        self.disabled.write_text("NetworkManager.service\n")
        self.assertIn("warn  NetworkManager.service is not enabled", self.check()[1])

    def test_broken_hyprland_config(self):
        self.verdict.write_text("general.lua:3: oops\n")
        code, out = self.check()
        self.assertEqual(code, 1)
        self.assertIn("general.lua:3: oops", out)

    def test_changed_files_are_counted(self):
        self.write("kitty/kitty.conf", MINE)
        self.write("mpv/mpv.conf", MINE)
        self.assertIn("warn  2 files differ from this clone", self.check()[1])

    def test_lock_screen_that_cannot_run(self):
        (self.config / "quicklock/quicklock").chmod(0o644)
        code, out = self.check()
        self.assertEqual(code, 1)
        self.assertIn("quicklock/quicklock is missing or not executable", out)

    def test_without_configs(self):
        shutil.rmtree(self.config)
        self.config.mkdir()
        code, out = self.check()
        self.assertEqual(code, 1)
        self.assertIn("run: ./install.sh --config", out)


if __name__ == "__main__":
    unittest.main()
