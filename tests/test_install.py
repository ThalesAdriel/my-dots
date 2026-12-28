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
    "hypr/hyprland/user.lua",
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
        return super().env(**{
            "QUICKGREET_DIR": str(self.tmp / "quickgreet"),
            "VCONSOLE_CONF": str(self.vconsole),
            "SYS_DIR": str(self.tmp / "sys"),
            "DISPLAY_MANAGER": str(self.tmp / "display-manager.service"),
            **extra,
        })


class Update(InstallTest):
    def test_keeps_personal_files(self):
        self.fill(PERSONAL)
        self.install("--update")
        self.assert_mine(PERSONAL)

    def test_says_what_the_new_version_needs(self):
        self.assertNotIn("Missing", self.install("--update"))
        self.stub("pacman", "printf 'tesseract\\nfuzzel\\n'; exit 127\n")
        self.assertIn("Missing packages, run: sudo pacman -S --needed tesseract fuzzel\n", self.install("--update"))

    def test_offers_to_install_it_on_a_terminal(self):
        log = self.tmp / "sudo.log"
        self.stub("pacman", "printf 'tesseract\\nfuzzel\\n'; exit 127\n")
        self.stub("sudo", f'echo "$*" >> "{log}"\n')
        for answer, installed in ((b"\n", ["pacman -Syu --needed tesseract fuzzel"]), (b"n\n", [])):
            with self.subTest(answer=answer):
                log.write_text("")
                master, slave = os.openpty()
                subprocess.run(["sh", str(REPO / "install.sh"), "--update"], env=self.env(), input=answer, stdout=slave, timeout=60, check=True)
                os.close(slave)
                shown = os.read(master, 65536).decode()
                os.close(master)
                self.assertEqual([line for line in log.read_text().splitlines() if line.startswith("pacman")], installed)
                self.assertEqual("Missing packages, run:" in shown, not installed)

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


class Upgrade(InstallTest):
    """A clone of this repo, and what was published after it."""

    def setUp(self):
        super().setUp()
        self.origin, self.clone = self.tmp / "origin", self.tmp / "my dots"
        shutil.copytree(REPO, self.origin, ignore=shutil.ignore_patterns(".git", "*.jpg", "*.png", "*.gif", "__pycache__"))
        self.git("init", "-q")
        self.commit()
        self.git("clone", "-q", str(self.origin), str(self.clone))
        self.state = self.tmp / "state/my-dots/installed"

    def env(self, **extra):
        return super().env(**{f"GIT_{who}_{what}": "a@b" for who in ("AUTHOR", "COMMITTER") for what in ("NAME", "EMAIL")}, **extra)

    def git(self, *args, where=None):
        return self.run_ok(["git", "-c", "init.defaultBranch=main", *args], cwd=where or self.origin).strip()

    def commit(self, where=None):
        self.git("add", "-A", where=where)
        self.git("commit", "-q", "-m", "feat: new", where=where)
        return self.git("rev-parse", "HEAD", where=where)

    def publish(self):
        """A new version, also of the installer itself."""
        (self.origin / "kitty/kitty.conf").write_text("new version\n")
        installer = self.origin / "install.sh"
        installer.write_text(installer.read_text().replace('echo "DONE!"', 'echo "DONE BY THE NEW ONE"'))
        return self.commit()

    def assert_version(self, commit):
        self.assertTrue(self.state.exists(), "the version was not written down")
        self.assertEqual(self.state.read_text(), f"{commit}\n{self.clone}\n")

    def upgrade(self, option="--upgrade"):
        result = subprocess.run([str(self.clone / "install.sh"), option], env=self.env(), stdin=subprocess.DEVNULL, text=True, capture_output=True, timeout=60)
        self.said = result.stdout + result.stderr
        return result.returncode

    def refused(self, why):
        before = {p: p.read_bytes() for p in self.config.rglob("*") if p.is_file()}
        self.assertEqual(self.upgrade(), 1, self.said)
        self.assertIn(why, self.said)
        self.assertEqual({p: p.read_bytes() for p in self.config.rglob("*") if p.is_file()}, before)

    def test_downloads_and_installs(self):
        self.write("hypr/hyprland/user.lua", MINE)
        new = self.publish()
        self.assertEqual(self.upgrade(), 0, self.said)
        self.assertIn("DONE BY THE NEW ONE", self.said)
        self.assertEqual((self.config / "kitty/kitty.conf").read_text(), "new version\n")
        self.assert_mine(["hypr/hyprland/user.lua"])
        self.assert_version(new)

    def test_update_only_installs_what_is_here(self):
        old = self.git("rev-parse", "HEAD", where=self.clone)
        self.publish()
        self.assertEqual(self.upgrade("--update"), 0, self.said)
        self.assertNotEqual((self.config / "kitty/kitty.conf").read_text(), "new version\n")
        # What Settings compares with what is online.
        self.assert_version(old)

    def test_dry_run_is_not_an_install(self):
        self.assertEqual(self.upgrade("--dry-run"), 0, self.said)
        self.assertFalse(self.state.exists())

    def test_my_own_changes_are_not_lost(self):
        self.publish()
        (self.clone / "kitty/kitty.conf").write_text(MINE)
        self.refused("so nothing was changed")
        self.assertEqual((self.clone / "kitty/kitty.conf").read_text(), MINE)
        # Not even to put them together, which is mine to do.
        self.git("checkout", "-q", ".", where=self.clone)
        (self.clone / "mpv/mpv.conf").write_text(MINE)
        mine = self.commit(where=self.clone)
        self.refused("so nothing was changed")
        self.assertEqual(self.git("rev-parse", "HEAD", where=self.clone), mine)

    def test_downloaded_without_git(self):
        shutil.rmtree(self.clone / ".git")
        self.refused("was not cloned with git")
        self.assertEqual(self.upgrade("--update"), 0, self.said)
        self.assert_version("")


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


class NvidiaShaders(Sandbox):
    """A process that ends compiles the shaders, so that the bar does not keep the memory of the compiler."""

    def setUp(self):
        super().setUp()
        self.bar = self.config / "qsbar"
        self.log = self.tmp / "log"
        self.mark = self.tmp / "cache/nvidia/qsbar-shaders"
        egl = self.tmp / "10_nvidia.json"
        egl.touch()
        text = (REPO / "qsbar/qsbar").read_text()
        self.assertIn("\negl=/usr/share/glvnd/egl_vendor.d/10_nvidia.json\n", text)
        self.write("qsbar/qsbar", text.replace("/usr/share/glvnd/egl_vendor.d/10_nvidia.json", str(egl)))
        self.write("qsbar/shaders.qml", "one")
        self.card("nvidia")
        self.stub("qs", f'echo "$(basename "$2")" >> "{self.log}"\n')

    def card(self, *drivers):
        self.stub("ls", "".join(f'echo "driver -> ../../bus/pci/drivers/{driver}"\n' for driver in drivers))

    def open(self):
        self.log.unlink(missing_ok=True)
        self.run_ok(["sh", str(self.bar / "qsbar")])
        return self.log.read_text().split()

    def test_once_per_version(self):
        self.assertEqual(self.open(), ["shaders.qml", "shell.qml"])
        self.assertEqual(self.open(), ["shell.qml"])
        self.write("qsbar/shaders.qml", "two")
        self.assertEqual(self.open(), ["shaders.qml", "shell.qml"])
        self.assertEqual(self.open(), ["shell.qml"])

    def test_again_when_the_cache_of_the_driver_is_cleared(self):
        self.open()
        shutil.rmtree(self.mark.parent)
        self.assertEqual(self.open(), ["shaders.qml", "shell.qml"])

    def test_the_bar_opens_even_if_they_fail(self):
        self.stub("qs", f'echo "$(basename "$2")" >> "{self.log}"\ncase $2 in *shaders.qml) exit 1 ;; esac\n')
        self.assertEqual(self.open(), ["shaders.qml", "shell.qml"])
        self.assertEqual(self.open(), ["shell.qml"])

    def test_the_bar_does_not_wait_for_ever(self):
        self.stub("qs", f'echo "$(basename "$2")" >> "{self.log}"\ncase $2 in *shaders.qml) exec sleep 30 ;; esac\n')
        start = time.monotonic()
        self.assertEqual(self.open(), ["shaders.qml", "shell.qml"])
        self.assertLess(time.monotonic() - start, 10)
        self.assertEqual(self.open(), ["shell.qml"])

    def test_the_bar_opens_even_if_the_mark_cannot_be_written(self):
        self.mark.mkdir(parents=True)
        self.assertEqual(self.open(), ["shaders.qml", "shell.qml"])

    def test_other_cards_are_left_alone(self):
        for drivers in (["amdgpu"], ["nvidia", "i915"]):
            with self.subTest(drivers=drivers):
                self.card(*drivers)
                self.assertEqual(self.open(), ["shell.qml"])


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

    def test_another_network_manager_is_not_cut_off(self):
        self.stub("sudo", f'echo "$@" >> "{self.tmp}/asked"\nexit 0\n')
        for name in ("flatpak", "gsettings", "xdg-user-dirs-update", "pacman-conf"):
            self.stub(name, "exit 0\n")
        self.stub("systemctl", 'case "$*" in "is-enabled iwd.service" | cat*) exit 0 ;; esac\nexit 1\n')
        for answer, expected in (
            ("\n", ["systemctl enable NetworkManager.service", "systemctl disable iwd.service"]),
            ("n\n", []),
        ):
            with self.subTest(answer=answer):
                (self.tmp / "asked").unlink(missing_ok=True)
                self.run_ok(["sh", str(REPO / "install.sh"), "--apps"], input="\n" + answer)
                asked = (self.tmp / "asked").read_text().splitlines()
                self.assertEqual([call for call in asked if re.search(r"NetworkManager\.service|iwd", call)], expected)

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

    def test_in_any_order(self):
        for args in (["--update", "--dry-run"], ["--config", "--dry-run"], ["--full", "--dry-run"]):
            with self.subTest(args=args):
                result = subprocess.run(["sh", str(REPO / "install.sh"), *args], env=self.env(), input="y\ny\n\n", capture_output=True, text=True, timeout=60)
                self.assertIn("Nothing was changed", result.stdout)
                self.assertEqual(self.tree(), {Path(".config"): None})

    def test_two_options_are_refused(self):
        for args in (["--update", "--config"], ["--dry-run", "--update", "--full"], ["--theme", "red", "blue"], ["--fonts", "red"]):
            with self.subTest(args=args):
                result = subprocess.run(["sh", str(REPO / "install.sh"), *args], env=self.env(), input="y\ny\n", capture_output=True, text=True, timeout=60)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("one option at a time", result.stderr)
                self.assertEqual(self.tree(), {Path(".config"): None})

    def test_full_before_rsync_is_installed(self):
        bare = self.tmp / "bare"
        bare.mkdir()
        for command in Path("/usr/bin").iterdir():
            if command.name != "rsync":
                (bare / command.name).symlink_to(command)
        result = self.run_ok(["sh", str(REPO / "install.sh"), "--dry-run", "--full"], env=self.env(PATH=f"{self.bin}:{bare}"))
        self.assertIn("==== Full install", result)
        self.assertIn("no list of files", result)

    def test_other_options_are_refused(self):
        result = subprocess.run(["sh", str(REPO / "install.sh"), "--dry-run", "--apps"], env=self.env(), capture_output=True, text=True, timeout=60)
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

    def theme(self, *args, answers="", ok=True):
        """What the WhiteSur installer was asked for."""
        (self.tmp / "theme-args").unlink(missing_ok=True)
        result = subprocess.run(["sh", str(REPO / "install.sh"), *args], env=self.env(), input=answers, capture_output=True, text=True, timeout=60)
        self.assertEqual(result.returncode == 0, ok, result.stdout + result.stderr)
        self.said = result.stdout + result.stderr
        return (self.tmp / "theme-args").read_text() if ok else None

    def args(self, color, extra=" --alternative"):
        return f"--dest {self.icons} --theme {color}{extra}\n"

    def in_use(self):
        return re.search(r'icon_theme = "(.*)"', (self.config / "hypr/hyprland/theme.lua").read_text()).group(1)

    def test_red_is_the_default_and_is_turned_on(self):
        self.install("--update")
        before = (self.config / "hypr/hyprland/theme.lua").read_text()
        self.assertEqual(self.theme("--theme"), self.args("red"))
        after = (self.config / "hypr/hyprland/theme.lua").read_text()
        self.assertEqual(after, before.replace('icon_theme = "Adwaita"', 'icon_theme = "WhiteSur-red-dark"'))
        self.assertNotEqual(after, before)
        self.assertIn('Net/IconThemeName "WhiteSur-red-dark"\n', (self.config / "xsettingsd/xsettingsd.conf").read_text())
        self.assertIn("icon-theme WhiteSur-red-dark", (self.tmp / "calls").read_text())

    def test_each_color_by_name_or_number(self):
        self.install("--update")
        self.theme("--theme")
        offered = re.findall(r"^  (\d)\) (\w+)$", self.said, re.M)
        self.assertEqual([color for _, color in offered], ["red", "blue", "purple", "pink", "orange", "yellow", "green", "grey", "nord"])
        for number, color in offered:
            # What the WhiteSur installer calls blue, and the folder it makes.
            option, name = ("default", "WhiteSur-dark") if color == "blue" else (color, f"WhiteSur-{color}-dark")
            for args, answers in ((["--theme"], f"{number}\n"), (["--theme"], f"{color}\n"), (["--theme", color], ""), ([], f"7\n{number}\n")):
                with self.subTest(args=args, answers=answers):
                    self.assertEqual(self.theme(*args, answers=answers), self.args(option))
                    self.assertEqual(self.in_use(), name)

    def test_a_color_that_does_not_exist(self):
        self.install("--update")
        self.assertEqual(self.theme("--theme", answers="beige\n0\n10\nred.\npink\n"), self.args("pink"))
        self.assertEqual(self.said.count("there is no"), 4)
        self.theme("--theme", "beige", ok=False)
        self.assertIn("red blue purple", self.said)
        self.assertEqual(self.in_use(), "WhiteSur-pink-dark")

    def test_enter_keeps_the_color_in_use(self):
        self.install("--update")
        for color in ("purple", "blue"):
            self.theme("--theme", color)
            self.assertEqual(self.theme("--theme", answers="\n"), self.args("default" if color == "blue" else color))

    def test_light_icons_for_a_light_desktop(self):
        self.install("--update")
        theme = self.config / "hypr/hyprland/theme.lua"
        theme.write_text(theme.read_text().replace("prefer-dark", "prefer-light"))
        self.theme("--theme", "green")
        self.assertEqual(self.in_use(), "WhiteSur-green-light")

    def test_colors_are_shown_on_a_terminal(self):
        self.install("--update")
        master, slave = os.openpty()
        subprocess.run(["sh", str(REPO / "install.sh"), "--theme"], env=self.env(), stdin=subprocess.DEVNULL, stdout=slave, timeout=60, check=True)
        os.close(slave)
        shown = os.read(master, 65536).decode()
        os.close(master)
        self.assertIn("  1) \033[48;2;254;129;128m    \033[0m red", shown)
        self.theme("--theme")
        self.assertNotIn("\033", self.said)

    def test_alternative_icons_unless_i_say_no(self):
        self.install("--update")
        for answer, extra in (("", " --alternative"), ("\n", " --alternative"), ("y\n", " --alternative"), ("n\n", ""), ("No\n", "")):
            for args, before in ((["--theme"], "\n"), ([], "7\n\n")):
                with self.subTest(answer=answer, args=args):
                    self.assertEqual(self.theme(*args, answers=before + answer), self.args("red", extra))

    def test_update_keeps_it(self):
        self.install("--update")
        self.theme("--theme", "purple")
        self.install("--update")
        self.assertEqual(self.in_use(), "WhiteSur-purple-dark")

    def test_another_commit_is_refused(self):
        self.fake_git("0" * 40)
        self.install("--update")
        self.theme("--theme", ok=False)
        self.assertFalse((self.tmp / "theme-args").exists(), "the script of an unknown commit ran")
        self.assertEqual(self.in_use(), "Adwaita")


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

    def pick(self, vconsole, answer=""):
        """What the login screen and input.lua end up with."""
        saved = self.config / "hypr/hyprland/input.lua"
        saved.unlink(missing_ok=True)
        self.vconsole.write_text(vconsole)
        self.run_ok(["sh", str(REPO / "install.sh"), "--config"], input="y\n" + answer)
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


class Full(InstallTest):
    """--full on a computer made up here: what it finds, what it does about it, and that it asks only once."""

    THEME = "hypr/hyprland/theme.lua"
    INPUT = "hypr/hyprland/input.lua"

    def setUp(self):
        super().setUp()
        self.calls = self.tmp / "calls"
        self.sys = self.tmp / "sys"
        self.icons = self.home / ".local/share/icons"
        self.has = {"hyprland"}
        self.units = {"NetworkManager.service"}
        self.broken = "nothing"
        self.stub("pacman-conf", "printf 'core\\nextra\\nmultilib\\n'\n")
        self.stub("flatpak", "exit 0\n")
        self.stub("gsettings", f'[ "$1" = set ] && echo "$*" >> "{self.calls}"; exit 0\n')
        self.stub("xdg-user-dirs-update", "exit 0\n")
        self.stub("gtk-update-icon-cache", "exit 0\n")
        commit = re.search(r"^THEME_COMMIT=(\w+)$", (REPO / "install.sh").read_text(), re.M).group(1)
        self.stub("git", f"""case "$*" in
*rev-parse*) echo {commit} ;;
*clone*) for last; do :; done; mkdir -p "$last"; echo 'echo "theme $*" >> "{self.calls}"' > "$last/install.sh" ;;
esac
""")

    def card(self, number, driver):
        target = self.sys / "drivers" / driver
        target.mkdir(parents=True, exist_ok=True)
        device = self.sys / f"class/drm/card{number}/device"
        device.mkdir(parents=True)
        (device / "driver").symlink_to(target)

    def usb(self, name, *kind):
        device = self.sys / "bus/usb/devices" / name
        device.mkdir(parents=True)
        for file, value in zip(("bInterfaceClass", "bInterfaceSubClass", "bInterfaceProtocol"), kind):
            (device / file).write_text(value + "\n")

    def full(self, answers="\n", option=("--full",), ok=True):
        """The output, and every command that ran as root."""
        self.calls.unlink(missing_ok=True)
        has, units = " ".join(self.has), " ".join(self.units)
        self.stub("pacman", f'[ "$1" = -T ] || exit 0\nshift\ncode=0\nfor p; do case " {has} " in *" $p "*) ;; *) echo "$p"; code=127 ;; esac; done\nexit $code\n')
        self.stub("systemctl", f'case "$1 {units} " in is-enabled*" $2 "*) ;; is-enabled*) exit 1 ;; esac\n')
        self.stub("sudo", f'echo "$*" >> "{self.calls}"\ncase "$*" in {self.broken}) exit 1 ;; tee*) cat > "{self.greetd}" ;; esac\nexit 0\n')
        result = subprocess.run(["sh", str(REPO / "install.sh"), *option], env=self.env(), input=answers, capture_output=True, text=True, timeout=60)
        self.assertEqual(result.returncode == 0, ok, result.stdout + result.stderr)
        return result.stdout, self.calls.read_text().splitlines() if self.calls.exists() else []

    def packages(self, calls):
        return next(call.split() for call in calls if call.startswith("pacman "))

    def find(self, out, what):
        return re.search(rf"^ +(?:\d\) )?{what} +(.*?) *$", out, re.M).group(1)

    def test_one_question(self):
        self.card(0, "amdgpu")
        out, calls = self.full()
        self.assertEqual(len(re.findall(r"\[y/n\]|cancel: ", out, re.I)), 1, out)
        self.assertEqual(self.packages(calls)[:4], ["pacman", "-Syu", "--needed", "--noconfirm"])
        for package in ("quickshell", "noto-fonts", "kitty", "steam"):
            self.assertIn(package, self.packages(calls))
        self.assertEqual(calls[0], "-v", "the password comes before anything else")
        self.assertTrue((self.config / "qsbar/shell.qml").exists())
        self.assertTrue(self.greetd.exists())
        self.assertIn("Reboot", out)
        self.assertIn("DONE!", out)

    def test_nothing_happens_without_a_yes(self):
        for answer in ("n\n", "", "what\n"):
            with self.subTest(answer=answer):
                _, calls = self.full(answer, ok=False)
                self.assertEqual(calls, [])
                self.assertEqual(list(self.config.iterdir()), [])

    def test_the_driver_of_each_graphics_card(self):
        for drivers, expected in (
            (["amdgpu"], {"vulkan-radeon"}),
            (["i915"], {"vulkan-intel"}),
            (["xe"], {"vulkan-intel"}),
            (["nouveau"], {"vulkan-nouveau"}),
            (["nvidia"], {"nvidia-utils"}),
            (["virtio-pci"], {"vulkan-swrast"}),
            (["amdgpu", "nvidia"], {"vulkan-radeon", "nvidia-utils"}),
            ([], {"vulkan-swrast"}),
        ):
            for repositories in ("core extra", "core extra multilib"):
                with self.subTest(drivers=drivers, repositories=repositories):
                    shutil.rmtree(self.sys, ignore_errors=True)
                    for number, driver in enumerate(drivers):
                        self.card(number, driver)
                    self.stub("pacman-conf", f"printf '%s\\n' {repositories}\n")
                    packages = self.packages(self.full()[1])
                    found = {p for p in packages if "vulkan" in p or p.endswith("nvidia-utils")}
                    if "multilib" in repositories:
                        expected = expected | {f"lib32-{p}" for p in expected}
                    self.assertEqual(found, expected)
                    self.assertEqual("libva-nvidia-driver" in packages, "nvidia" in drivers)

    def test_what_already_does_the_job_stays(self):
        self.card(0, "nvidia")
        self.assertIn("pipewire-jack", self.packages(self.full()[1]))
        self.has |= {"jack", "nvidia-utils"}
        packages = self.packages(self.full()[1])
        self.assertNotIn("pipewire-jack", packages)
        self.assertNotIn("nvidia-utils", packages)
        self.assertIn("lib32-nvidia-utils", packages)

    def test_bluetooth_only_with_an_adapter(self):
        self.usb("1-1:1.0", "03", "01", "02")
        out, calls = self.full()
        self.assertNotIn("bluez", self.packages(calls))
        self.assertNotIn("systemctl enable --now bluetooth.service", calls)
        self.assertEqual(self.find(out, "bluetooth"), "no, there is no adapter")

        self.usb("1-2:1.0", "e0", "01", "01")
        out, calls = self.full()
        self.assertIn("bluez", self.packages(calls))
        self.assertIn("systemctl enable --now bluetooth.service", calls)
        self.assertEqual(self.find(out, "bluetooth"), "yes")

        shutil.rmtree(self.sys)
        (self.sys / "class/bluetooth/hci0").mkdir(parents=True)
        self.assertIn("bluez", self.packages(self.full()[1]))

    def test_brightness_only_with_a_backlight(self):
        self.assertNotIn("brightnessctl", self.packages(self.full()[1]))
        (self.sys / "class/backlight/intel_backlight").mkdir(parents=True)
        self.assertIn("brightnessctl", self.packages(self.full()[1]))

    def used_icons(self):
        return re.search(r'icon_theme = "(.*)"', (self.config / self.THEME).read_text()).group(1)

    def test_icons(self):
        for current, installed, expected in (
            ("", "", "WhiteSur-red-dark"),
            ("Adwaita", "Adwaita", "WhiteSur-red-dark"),
            ("Papirus", "Papirus", "Papirus"),
            # Chosen once and removed since.
            ("Papirus", "", "WhiteSur-red-dark"),
        ):
            with self.subTest(current=current, installed=installed):
                shutil.rmtree(self.config)
                shutil.rmtree(self.icons, ignore_errors=True)
                self.config.mkdir()
                (self.icons / installed).mkdir(parents=True)
                self.stub("gsettings", f"""[ "$1" = get ] && echo "'{current}'"; exit 0\n""")
                out, calls = self.full()
                self.assertEqual(self.used_icons(), expected)
                self.assertIn("WhiteSur" if expected != "Papirus" else "Papirus", self.find(out, "icons"))
                self.assertEqual(any(call.startswith("theme ") for call in calls), expected != "Papirus")

    def test_goes_on_when_the_theme_fails(self):
        self.stub("git", "exit 1\n")
        out, _ = self.full()
        self.assertIn("going on without it", out)
        self.assertIn("DONE!", out)
        self.assertEqual(self.used_icons(), "Adwaita")

    def test_goes_on_without_flathub(self):
        self.stub("flatpak", "exit 1\n")
        self.assertIn("DONE!", self.full()[0])
        self.assertTrue((self.config / "qsbar/shell.qml").exists())

    def keyboard(self):
        return re.search(r"QUICKGREET_KB_LAYOUT=(\S*) QUICKGREET_KB_VARIANT=(\S*) ", self.greetd.read_text()).groups()

    def test_keyboard(self):
        self.vconsole.write_text("KEYMAP=fr\n")
        self.stub("xkbcli", 'case "$*" in *nothing*) exit 1 ;; esac\n')
        for layout, variant, picked, expected in (
            ("us", "intl", "true", ("us", "intl")),
            ("de", "[[EMPTY]]", "true", ("de", "")),
            # What Hyprland uses when nobody chose.
            ("us", "[[EMPTY]]", "false", ("fr", "")),
            ("nothing", "[[EMPTY]]", "true", ("fr", "")),
        ):
            with self.subTest(layout=layout, variant=variant, picked=picked):
                shutil.rmtree(self.config)
                self.config.mkdir()
                self.stub("hyprctl", f"""case "$*" in
"-i 0 getoption input:kb_layout") printf 'str: {layout}\\nset: {picked}\\n' ;;
"-i 0 getoption input:kb_variant") printf 'str: {variant}\\nset: {picked}\\n' ;;
esac
""")
                out, _ = self.full()
                self.assertEqual(self.keyboard(), expected)
                self.assertEqual(self.find(out, "keyboard"), " ".join(expected).strip())

    def test_over_these_dots_my_settings_stay(self):
        self.install("--update")
        self.fill(PRESERVED)
        self.write(self.THEME, 'return {\n    icon_theme = "Papirus",\n}\n')
        self.write("xsettingsd/xsettingsd.conf", 'Net/IconThemeName "Other"\n')
        (self.icons / "Papirus").mkdir(parents=True)
        self.write(self.INPUT, 'hl.config({\n\tinput = {\n\t\tkb_layout = "de",\n\t},\n})\n')
        before = {path: (self.config / path).read_text() for path in PRESERVED + [self.INPUT]}
        self.write("qsbar/shell.qml", MINE)
        out, calls = self.full()
        self.assertEqual({path: (self.config / path).read_text() for path in before}, before)
        self.assertNotEqual((self.config / "qsbar/shell.qml").read_text(), MINE)
        self.assertFalse(any(call.startswith("theme ") for call in calls))
        self.assertIn("already here", self.find(out, "dotfiles"))
        self.assertEqual(self.find(out, "icons"), "Papirus")
        self.assertEqual(self.find(out, "keyboard"), "de, as in Settings")
        self.assertNotIn("Reboot", out)

    def test_over_these_dots_the_keyboard_written_in_general_lua_stays(self):
        self.install("--update")
        general = self.config / "hypr/hyprland/general.lua"
        general.write_text(general.read_text().replace('kb_layout = "br"', 'kb_layout = "es"').replace('kb_variant = "abnt2"', 'kb_variant = ""'))
        self.full()
        self.assertEqual(self.used_icons(), "Adwaita")
        self.assertEqual(self.keyboard_saved(), ("es", ""))
        self.assertEqual(self.keyboard(), ("es", ""))

    def login(self, calls):
        return [call for call in calls if re.fullmatch(r"systemctl (enable|disable) (greetd|sddm|ly@tty2)\.service", call)]

    def test_takes_the_place_of_another_login_screen(self):
        link = self.tmp / "display-manager.service"
        link.symlink_to("/usr/lib/systemd/system/sddm.service")
        swap = ["systemctl disable sddm.service", "systemctl enable greetd.service"]
        out, calls = self.full()
        self.assertEqual(self.login(calls), swap)
        self.assertEqual(self.find(out, "login"), "quickgreet, in place of sddm")

        self.broken = "*'enable greetd'*"
        self.assertEqual(self.login(self.full()[1]), swap + ["systemctl enable sddm.service"], "left without a login screen")

        self.broken = "nothing"
        link.unlink()
        link.symlink_to("/usr/lib/systemd/system/greetd.service")
        self.assertEqual(self.login(self.full()[1]), swap[1:])

    def test_ly_has_a_name_of_its_own(self):
        wants = self.tmp / "multi-user.target.wants"
        wants.mkdir()
        (wants / "ly@tty2.service").symlink_to("/usr/lib/systemd/system/ly@.service")
        swap = ["systemctl disable ly@tty2.service", "systemctl enable greetd.service"]
        self.assertEqual(self.login(self.full()[1]), swap)
        # Both on, which is what an install before this one left.
        (self.tmp / "display-manager.service").symlink_to("/usr/lib/systemd/system/greetd.service")
        self.assertEqual(self.login(self.full()[1]), swap)

    def test_the_others_that_install_the_login_screen(self):
        (self.tmp / "display-manager.service").symlink_to("/usr/lib/systemd/system/sddm.service")
        for option in ("--config", "--greeter"):
            with self.subTest(option=option):
                out, calls = self.full("y\n\n", (option,))
                self.assertIn("in place of sddm", out.split("Continue?")[0])
                self.assertEqual(self.login(calls), ["systemctl disable sddm.service", "systemctl enable greetd.service"])

    def network(self, calls):
        return [call for call in calls if re.search(r"NetworkManager\.service|iwd|networkd", call)]

    def test_takes_the_place_of_another_network_manager(self):
        self.assertEqual(self.network(self.full()[1]), ["systemctl enable --now NetworkManager.service"])

        self.units = {"iwd.service", "systemd-networkd.service"}
        out, calls = self.full()
        # Without --now, or the network would go away in the middle.
        self.assertEqual(self.network(calls), ["systemctl enable NetworkManager.service", "systemctl disable iwd.service", "systemctl disable systemd-networkd.service"])
        self.assertIn("in place of iwd systemd-networkd", self.find(out, "network"))

        self.broken = "*'enable NetworkManager'*"
        self.assertEqual(self.network(self.full()[1]), ["systemctl enable NetworkManager.service"], "left without a network")

        # iwd working for NetworkManager.
        self.broken = "nothing"
        self.units.add("NetworkManager.service")
        self.assertEqual(self.network(self.full()[1]), ["systemctl enable --now NetworkManager.service"])

    def keyboard_saved(self):
        self.assertTrue((self.config / self.INPUT).exists(), "no keyboard was saved")
        text = (self.config / self.INPUT).read_text()
        return tuple(re.search(rf'\t{key} = "(.*)"', text).group(1) for key in ("kb_layout", "kb_variant"))

    def numbers(self, out):
        """The number of each line, as last shown."""
        return {what: number for number, what in re.findall(r"^  (\d)\) (\w+)", out[out.rindex("==== Full"):], re.M)}

    def test_change(self):
        (self.tmp / "display-manager.service").symlink_to("/usr/lib/systemd/system/sddm.service")
        self.units = {"iwd.service"}
        self.usb("1-2:1.0", "e0", "01", "01")
        shown = self.numbers(self.full("n\n", ok=False)[0])
        self.assertEqual(shown, {"keyboard": "1", "icons": "2", "bluetooth": "3", "login": "4", "network": "5"})

        # A layout, no WhiteSur, and the other three only change sides.
        out, calls = self.full("1\nde neo\n2\n0\n3\n4\n5\n\n")
        self.assertEqual(self.keyboard_saved(), ("de", "neo"))
        self.assertEqual(self.used_icons(), "Adwaita")
        self.assertNotIn("bluez", self.packages(calls))
        self.assertEqual(self.login(calls), [])
        self.assertFalse(self.greetd.exists())
        self.assertEqual(self.network(calls), [])
        self.assertEqual(out.count("==== Full install"), 6)

    def test_change_twice_is_no_change(self):
        (self.tmp / "display-manager.service").symlink_to("/usr/lib/systemd/system/sddm.service")
        self.units = {"iwd.service"}
        self.usb("1-2:1.0", "e0", "01", "01")
        _, calls = self.full("3\n3\n4\n4\n5\n5\n\n")
        self.assertIn("bluez", self.packages(calls))
        self.assertEqual(self.login(calls), ["systemctl disable sddm.service", "systemctl enable greetd.service"])
        self.assertIn("systemctl enable NetworkManager.service", calls)

    def test_color(self):
        out, calls = self.full("2\npurple\nn\n\n")
        self.assertIn(f"theme --dest {self.icons} --theme purple", calls)
        self.assertEqual(self.used_icons(), "WhiteSur-purple-dark")
        self.assertIn("WhiteSur, red folders (or blue purple pink orange yellow green grey nord)\n", out)
        self.assertIn("WhiteSur, purple folders (or red blue pink orange yellow green grey nord)\n", out)
        # On top of what is installed, going back to the alternative icons.
        out, calls = self.full("3\n6\n\n\n")
        self.assertIn("WhiteSur-purple-dark", self.find(out, "icons"))
        self.assertIn(f"theme --dest {self.icons} --theme yellow --alternative", calls)
        self.assertEqual(self.used_icons(), "WhiteSur-yellow-dark")

    def test_enter_keeps_my_own_icons(self):
        (self.icons / "Papirus").mkdir(parents=True)
        self.stub("gsettings", """[ "$1" = get ] && echo "'Papirus'"; exit 0\n""")
        self.full("2\n\n\n")
        self.assertEqual(self.used_icons(), "Papirus")

    def test_a_line_that_does_not_exist(self):
        out, calls = self.full("9\n0\nc\nn\n", ok=False)
        self.assertEqual(out.count('there is no "'), 3)
        self.assertEqual(calls, [])

    def test_can_start_over(self):
        self.install("--update")
        self.write("hypr/hyprland/gaming.lua", MINE)
        self.full("1\n\n")
        self.assertNotEqual((self.config / "hypr/hyprland/gaming.lua").read_text(), MINE)

    def test_pacman_asks_when_it_has_to(self):
        self.broken = "*--noconfirm*"
        _, calls = self.full()
        tries = [call for call in calls if call.startswith("pacman ")]
        self.assertEqual(tries[1:], [tries[0].replace(" --noconfirm", "")])

    def test_nothing_else_happens_when_pacman_fails(self):
        self.broken = "pacman*"
        _, calls = self.full(ok=False)
        self.assertTrue(calls[-1].startswith("pacman "))
        self.assertEqual(list(self.config.iterdir()), [])

    def test_dry_run_only_tells(self):
        self.card(0, "amdgpu")
        out, calls = self.full("", ("--dry-run", "--full"))
        self.assertEqual(calls, [])
        self.assertEqual(self.find(out, "graphics"), "amdgpu")
        self.assertIn("new      qsbar/shell.qml", out)
        self.assertEqual(list(self.config.iterdir()), [])


class Check(InstallTest):
    def setUp(self):
        super().setUp()
        self.missing = self.tmp / "missing"
        self.missing.write_text("")
        self.disabled = self.tmp / "disabled"
        self.disabled.write_text("")
        self.verdict = self.tmp / "verdict"
        self.verdict.write_text("config ok\n")
        self.stub("pacman", f'[ "$1" = -T ] || {{ echo "$*" >> "{self.tmp}/changed"; exit; }}\nshift\ncode=0\nfor p; do ! grep -x "$p" "{self.missing}" || code=127; done\nexit $code\n')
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

    def test_bluetooth_only_counts_with_an_adapter(self):
        self.missing.write_text("bluez\n")
        self.disabled.write_text("bluetooth.service\n")
        self.assertEqual(self.check()[1], "Nothing to fix.")
        (self.tmp / "sys/class/bluetooth/hci0").mkdir(parents=True)
        out = self.check()[1]
        self.assertIn("warn  apps and fonts missing, run: sudo pacman -S --needed bluez\n", out)
        self.assertIn("warn  bluetooth.service is not enabled", out)

    def test_graphics_driver_missing(self):
        self.missing.write_text("vulkan-swrast\n")
        self.assertIn("sudo pacman -S --needed vulkan-swrast\n", self.check()[1])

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
