"""Runs the shells' QML in the real Quickshell, offscreen."""
import hashlib
import json
import os
import re
import shutil
import signal
import subprocess
import time
import unittest
from datetime import datetime
from pathlib import Path

from helpers import REPO, Sandbox

# The exit comes from a timer, because Qt.exit() does nothing before the event loop is running.
LOAD_TEST = """import QtQuick
import Quickshell
IMPORTS

ShellRoot {
    Timer {
        interval: 100
        running: true
        onTriggered: {
            const files = Quickshell.env("TEST_FILES").split(":");
            let count = 0;
            for (const file of files) {
                const component = Qt.createComponent("root:/" + file, Component.PreferSynchronous);
                if (component.status === Component.Ready)
                    count++;
                else
                    console.log("BROKEN " + file + " " + component.errorString());
            }
            console.log("RESULT " + count);
            Qt.exit(0);
        }
    }
}
"""


class Qml(Sandbox):
    def launch(self, shell_qml, **env):
        if not (self.bin / "hyprctl").exists():
            self.stub("hyprctl", "echo '[]'\n")
        try:
            result = subprocess.run(
                ["qs", "--no-color", "-p", str(shell_qml)],
                env=self.env(QT_QUICK_BACKEND="software", **env),
                text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=30,
            )
        except subprocess.TimeoutExpired as error:
            self.fail(f"quickshell did not finish\n{(error.stdout or b'').decode()}")
        self.assertIn("RESULT ", result.stdout, result.stdout)
        return result.stdout

    def settings_file(self, shell_qml):
        shell = hashlib.md5(str(shell_qml).encode()).hexdigest()
        return self.tmp / f"state/quickshell/by-shell/{shell}/settings.json"

    def copy(self, test, **settings):
        """The bar with one of tests/qml in the place of its shell.qml, and what was picked in Settings before."""
        target = self.tmp / "qsbar"
        shutil.copytree(REPO / "qsbar", target, dirs_exist_ok=True)
        shutil.copy(REPO / "tests/qml" / test, target / "shell.qml")
        saved = self.settings_file(target / "shell.qml")
        saved.parent.mkdir(parents=True, exist_ok=True)
        saved.write_text(json.dumps(settings))
        return target

    def swap(self, file, old, new):
        text = file.read_text()
        self.assertIn(old, text)
        file.write_text(text.replace(old, new))


class BrightnessOption(Qml):
    def setUp(self):
        super().setUp()
        self.input = self.config / "hypr/hyprland/input.lua"
        self.input.parent.mkdir(parents=True)

    def act(self, action):
        target = self.tmp / "qsbar"
        shutil.copytree(REPO / "qsbar", target, dirs_exist_ok=True)
        shutil.copy(REPO / "tests/qml/InputTest.qml", target / "shell.qml")
        output = self.launch(target / "shell.qml", TEST_ACTION=action, QT_QPA_PLATFORM="offscreen")
        self.assertIn("RESULT ok", output)
        return re.search(r"STATE (\w+) (\w+)", output).groups()

    def saved(self):
        self.assertTrue(self.input.is_file(), "input.lua was not written")
        return json.loads(re.search(r"^-- qsbar-input: (.*)$", self.input.read_text(), re.M).group(1))

    def test_toggle_is_saved_and_read_back(self):
        self.assertEqual(self.act("toggle"), ("false", "true"))
        self.assertIs(self.saved()["invert_brightness_keys"], True)
        # A new qsbar reads it, and the same click turns it off.
        self.assertEqual(self.act("toggle"), ("true", "false"))
        self.assertIs(self.saved()["invert_brightness_keys"], False)

    def test_restore_defaults_turns_it_off(self):
        self.act("toggle")
        self.assertEqual(self.act("restore"), ("true", "false"))
        self.assertIs(self.saved()["invert_brightness_keys"], False)

    def test_old_file_keeps_its_other_values(self):
        self.input.write_text('-- qsbar-input: {"kb_layout":"us","kb_variant":"","repeat_rate":50}\n')
        self.assertEqual(self.act("toggle"), ("false", "true"))
        saved = self.saved()
        self.assertEqual((saved["kb_layout"], saved["kb_variant"], saved["repeat_rate"]), ("us", "", 50))

    def test_saved_file_is_valid_lua(self):
        self.act("toggle")
        self.run_ok(["luac", "-p", str(self.input)])


class Wayland(Qml):
    """Panels and the lock screen need a compositor, so these run inside a headless sway."""

    monitors = 1

    def setUp(self):
        super().setUp()
        config = self.tmp / "sway"
        config.write_text("xwayland disable\n")
        log = open(self.tmp / "sway.log", "w")
        self.addCleanup(log.close)
        sway = subprocess.Popen(
            ["sway", "-c", str(config)], stdout=log, stderr=log,
            env=self.env(WLR_BACKENDS="headless", WLR_HEADLESS_OUTPUTS=str(self.monitors), WLR_RENDERER="pixman", WLR_LIBINPUT_NO_DEVICES="1"),
        )
        self.addCleanup(self.stop, sway)
        deadline = time.monotonic() + 10
        while not (sockets := [p for p in self.runtime.glob("wayland-*") if p.suffix != ".lock"]):
            self.assertIsNone(sway.poll(), (self.tmp / "sway.log").read_text())
            self.assertLess(time.monotonic(), deadline, "sway did not start")
            time.sleep(0.05)
        self.wayland = {"QT_QPA_PLATFORM": "wayland", "WAYLAND_DISPLAY": sockets[0].name}
        self.sway_env = self.env(SWAYSOCK=str(next(self.runtime.glob("sway-ipc.*"))))
        self.stub("hyprctl", "echo '[]'\n")

    def sway(self, *command):
        return json.loads(self.run_ok(["swaymsg", "-r", *command], env=self.sway_env))

    def windows(self):
        nodes, found = [self.sway("-t", "get_tree")], []
        while nodes:
            node = nodes.pop()
            nodes += node["nodes"] + node["floating_nodes"]
            if node.get("app_id"):
                found.append((node["app_id"], node["name"], node["focused"]))
        return found

    def assertWindows(self, *expected):
        deadline = time.monotonic() + 8
        while (windows := self.windows()) != list(expected):
            self.assertLess(time.monotonic(), deadline, f"{windows}\n{self.log.read_text()}")
            time.sleep(0.1)

    @staticmethod
    def stop(process):
        process.terminate()
        try:
            process.wait(5)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()

    def start(self, shell, first_login=False):
        """Opens a shell as shipped, in the background."""
        shutil.copytree(REPO / shell, self.config / shell, dirs_exist_ok=True)
        # Without it the bar greets who has just arrived.
        settings = self.settings_file(self.config / shell / "shell.qml")
        if not first_login and not settings.exists():
            settings.parent.mkdir(parents=True, exist_ok=True)
            settings.write_text("{}")
        self.log = self.tmp / "qs.log"
        out = open(self.log, "w")
        self.addCleanup(out.close)
        process = subprocess.Popen(
            ["qs", "--no-color", "-p", str(self.config / shell / "shell.qml")],
            env=self.env(QT_QUICK_BACKEND="software", **self.wayland), stdout=out, stderr=out,
        )
        self.addCleanup(self.stop, process)
        deadline = time.monotonic() + 20
        while "Configuration Loaded" not in self.log.read_text():
            self.assertIsNone(process.poll(), self.log.read_text())
            self.assertLess(time.monotonic(), deadline, self.log.read_text())
            time.sleep(0.1)
        return process


class PlankMonitor(Qml):
    """Two monitors, 0 and 1. The windows go from the most recent to the oldest."""

    def click(self, monitor, *windows):
        clients = [
            {"address": f"0x{address}", "mapped": True, "class": "kitty" if address[0] == "c" else "testapp", "title": address, "pid": 100,
             "monitor": on, "workspace": {"id": on + 1}, "focusHistoryID": order if focused else order + 1}
            for order, (address, on, focused) in enumerate(windows)
        ]
        (self.tmp / "clients.json").write_text(json.dumps(clients))
        log = self.tmp / "hyprctl.log"
        log.write_text("")
        self.stub("hyprctl", f'case "$*" in *clients*) cat "{self.tmp}/clients.json" ;; *) echo "$*" >> "{log}" ;; esac\n')
        target = self.tmp / "qsbar"
        shutil.copytree(REPO / "qsbar", target, dirs_exist_ok=True)
        shutil.copy(REPO / "tests/qml/PlankTest.qml", target / "shell.qml")
        output = self.launch(target / "shell.qml", TEST_MONITOR=str(monitor), QT_QPA_PLATFORM="offscreen")
        self.items = {int(on): items.split() for on, items in re.findall(r"ITEMS (-?\d) (.*)$", output, re.M)}
        asked = set(re.findall(r"address:0x(\w+)", log.read_text()))
        self.assertEqual(len(asked), 1, log.read_text())
        return asked.pop()

    def test_window_of_the_clicked_monitor_wins(self):
        windows = [("a1", 0, False), ("b1", 1, False), ("b2", 1, False)]
        self.assertEqual(self.click(1, *windows), "b1")
        self.assertEqual(self.click(0, *windows), "a1")

    def test_other_monitor_when_there_is_none_here(self):
        self.assertEqual(self.click(1, ("a1", 0, False), ("a2", 0, False)), "a1")

    def test_next_window_stays_on_the_monitor(self):
        self.assertEqual(self.click(1, ("b1", 1, True), ("a1", 0, False), ("b2", 1, False)), "b2")

    def test_next_window_goes_to_the_other_monitor_after_this_one(self):
        self.assertEqual(self.click(1, ("b1", 1, True), ("a1", 0, False)), "a1")

    def test_focused_on_the_other_monitor(self):
        self.assertEqual(self.click(1, ("a1", 0, True), ("a2", 0, False), ("b1", 1, False)), "b1")

    def test_only_the_windows_of_each_monitor(self):
        # kitty is one of the pinned apps, which stay on every monitor.
        self.click(1, ("b1", 1, True), ("c1", 0, False), ("b2", 1, False))
        self.assertEqual(self.items[-1], ["firefox:0", "kitty:1", "luciole:0", "testapp:2"])
        self.assertEqual(self.items[0], ["firefox:0", "kitty:1", "luciole:0"])
        self.assertEqual(self.items[1], ["firefox:0", "kitty:0", "luciole:0", "testapp:2"])


class Monitors(Wayland):
    """The shipped qsbar on two monitors. Tells where things are by the height they take from the windows."""

    monitors = 2
    bar, plank = 25, 78

    def setUp(self):
        super().setUp()
        self.settings = self.settings_file(self.config / "qsbar/shell.qml")
        self.settings.parent.mkdir(parents=True)

    def pick(self, **settings):
        defaults = {"barMonitor": "", "plankMonitor": "", "plankOverWindows": False}
        self.settings.write_text(json.dumps({"plankEnabled": True, **defaults, **settings}))

    def open(self, **settings):
        self.pick(**settings)
        self.start("qsbar")
        # It saves every setting once when it opens, over a change made at that very moment.
        deadline = time.monotonic() + 8
        while "barColor" not in self.settings.read_text():
            self.assertLess(time.monotonic(), deadline, self.log.read_text())
            time.sleep(0.1)

    def taken(self):
        heights = {output["name"]: output["rect"]["height"] for output in self.sway("-t", "get_outputs")}
        areas = {w["output"]: w["rect"] for w in self.sway("-t", "get_workspaces")}
        return {name.removeprefix("HEADLESS-"): (area["y"], heights[name] - area["y"] - area["height"]) for name, area in areas.items()}

    def assertTaken(self, expected):
        deadline = time.monotonic() + 8
        while (taken := self.taken()) != expected:
            self.assertLess(time.monotonic(), deadline, f"{taken} is not {expected}\n{self.log.read_text()}")
            time.sleep(0.1)

    def test_each_on_the_monitor_i_picked(self):
        self.open()
        self.assertTaken({"1": (self.bar, self.plank), "2": (self.bar, self.plank)})
        self.pick(barMonitor="HEADLESS-1", plankMonitor="HEADLESS-2")
        self.assertTaken({"1": (self.bar, 0), "2": (0, self.plank)})
        self.pick(barMonitor="HEADLESS-2")
        self.assertTaken({"1": (0, self.plank), "2": (self.bar, self.plank)})

    def test_an_unplugged_monitor_comes_back(self):
        self.open(barMonitor="HEADLESS-1", plankMonitor="HEADLESS-3")
        # The Plank has to be somewhere, and on one monitor only.
        time.sleep(2)
        self.assertEqual(sorted(plank for _, plank in self.taken().values()), [0, self.plank])
        self.sway("create_output")
        self.assertTaken({"1": (self.bar, 0), "2": (0, 0), "3": (0, self.plank)})
        self.sway("output", "HEADLESS-1", "unplug")
        self.sway("output", "HEADLESS-3", "unplug")
        self.assertTaken({"2": (self.bar, self.plank)})

    def test_plank_over_the_windows(self):
        self.open(plankOverWindows=True)
        self.assertTaken({"1": (self.bar, 0), "2": (self.bar, 0)})
        self.pick()
        self.assertTaken({"1": (self.bar, self.plank), "2": (self.bar, self.plank)})


class SettingsWindow(Wayland):
    """Settings is a window like any other, opened and closed by the same command."""

    def setUp(self):
        super().setUp()
        self.start("qsbar")

    def ask(self, *call):
        return self.run_ok(["qs", "ipc", "-p", str(self.config / "qsbar/shell.qml"), "call", *call], env=self.env(**self.wayland))

    def settings(self, action):
        self.ask("settings", action)

    def test_opens_and_closes(self):
        self.settings("toggle")
        self.assertWindows(("preferences-system", "Settings", True))
        # By its class it floats in Hyprland, which tiles everything else.
        rule = re.search(r'class = "\^\(preferences-system\)\$" \},\n\tfloat = true', (REPO / "hypr/hyprland/rules.lua").read_text())
        self.assertIsNotNone(rule)
        self.settings("toggle")
        self.assertWindows()

    def test_closed_from_outside_opens_again(self):
        self.settings("open")
        self.assertWindows(("preferences-system", "Settings", True))
        self.sway('[app_id="preferences-system"]', "kill")
        self.assertWindows()
        self.settings("toggle")
        self.assertWindows(("preferences-system", "Settings", True))

    def test_tells_the_script_what_to_read(self):
        # From the first moment, with Settings never opened.
        self.assertEqual(self.ask("text", "begin"), "eng\n")

    def test_is_not_closed_from_another_workspace(self):
        self.settings("toggle")
        self.assertWindows(("preferences-system", "Settings", True))
        self.sway("workspace", "2")
        self.assertWindows(("preferences-system", "Settings", False))
        # Hyprland is the one asked to bring it to the front, and here there is only sway.
        self.settings("toggle")
        time.sleep(1)
        self.assertWindows(("preferences-system", "Settings", False))


class FirstLogin(Wayland):
    def test_welcome_only_once(self):
        process = self.start("qsbar", first_login=True)
        self.assertWindows(("preferences-system", "Settings", True))
        self.stop(process)
        self.start("qsbar")
        time.sleep(3)
        self.assertWindows()


class NothingLeftBehind(Wayland):
    def test_what_the_bar_started_ends_with_it(self):
        pids = self.tmp / "pids"
        # The command to hold it for comes after the options, as in the real one.
        self.stub("systemd-inhibit", f'echo $$ >> "{pids}"\nwhile case $1 in --*) true ;; *) false ;; esac; do shift; done\n"$@"\n')
        self.stub("wl-paste", f'[ "$1" = --watch ] || exit 0\necho $$ >> "{pids}"\nexec sleep 60\n')
        settings = self.settings_file(self.config / "qsbar/shell.qml")
        settings.parent.mkdir(parents=True)
        settings.write_text(json.dumps({"keepAwake": True, "copySoundEnabled": True}))
        bar = self.start("qsbar")
        self.wait(lambda: pids.exists() and len(pids.read_text().split()) == 2, "they did not start")
        started = pids.read_text().split()
        self.assertTrue(all(map(self.runs, started)))
        bar.kill()
        bar.wait()
        self.wait(lambda: not any(map(self.runs, started)), "still there without the bar")

    @staticmethod
    def runs(pid):
        # In a container what ends without a parent can stay listed as a zombie.
        try:
            return Path("/proc", pid, "stat").read_text().rpartition(")")[2].split()[0] != "Z"
        except FileNotFoundError:
            return False

    def wait(self, done, problem):
        deadline = time.monotonic() + 8
        while not done():
            self.assertLess(time.monotonic(), deadline, problem)
            time.sleep(0.05)


class Shelf(Wayland):
    """The bars of two monitors and the panel that comes down from one of them."""

    monitors = 2

    def use(self, *steps, **settings):
        """What is on the shelf and the monitor it is open on, after each step."""
        target = self.copy("ShelfTest.qml", **settings)
        output = self.launch(target / "shell.qml", TEST_STEPS=" ".join(steps), **self.wayland)
        self.assertNotIn("TypeError", output)
        return [state.strip() for state in re.findall(r"SHELF (.*)$", output, re.M)]

    def test_comes_down_where_the_drag_is_and_leaves_with_it(self):
        self.assertEqual(self.use("peek:2", "wait"), ["2:", ""])

    def test_a_drop_stays(self):
        self.assertEqual(self.use("peek:1", "drop:/tmp/a.png", "wait"), ["1:", "1:a.png", "1:a.png"])
        # And is still there the next time, with the panel closed.
        self.assertEqual(self.use("wait"), ["a.png"])

    def test_hides_after_a_drop(self):
        self.assertEqual(self.use("peek:1", "drop:/tmp/a.png", "wait", shelfAutoHideAfterDrop=True), ["1:", "1:a.png", "a.png"])

    def test_several_files_and_the_last_one_out(self):
        self.assertEqual(
            self.use("open:1", "drop:/tmp/a.png,/tmp/b.txt", "remove", "remove"),
            ["1:", "1:b.txt a.png", "1:a.png", ""],
        )

    def test_on_a_monitor_without_a_bar(self):
        self.assertEqual(self.use("open:2", barMonitor="HEADLESS-1"), ["1:"])


class TextSelection(Wayland):
    """The text of a picture, over the two monitors it can come from, and a picture of 400 by 100."""

    monitors = 2

    def setUp(self):
        super().setUp()
        self.sway("output HEADLESS-1 position 0 0; output HEADLESS-2 position -1280 0")
        script = self.write("hypr/hyprland/scripts/screenshot_text.sh", f'#!/bin/sh\nprintf "%s\\n" "$@" > "{self.tmp}/copied"\n')
        script.chmod(0o755)
        self.picture, self.other = self.tmp / "a.ppm", self.tmp / "b.ppm"
        for picture in (self.picture, self.other):
            picture.write_bytes(b"P6 400 100 255\n" + bytes(400 * 100 * 3))
        self.table = self.words("first", (0, 10, 10, 40, "Two"), (0, 60, 10, 80, " words"), (0, 300, 12, 50, " far"), (2, 10, 60, 50, "日本"), (2, 60, 60, 20, "語"), (2, 90, 60, 60, " (end)"))
        self.open = ["ipc", "open", "100,50 400x100", str(self.picture)]
        self.read = ["ipc", "words", str(self.picture), str(self.table)]

    def words(self, name, *words):
        """What the script writes, from the line, place and width in pixels of each word."""
        table = self.tmp / name
        table.write_text("".join(f"{line}\t{x / 400}\t{y / 100}\t{width / 400}\t0.2\t{word}\n" for line, x, y, width, word in words))
        return table

    def use(self, *steps):
        """What is on the screen after each step, None for nothing."""
        target = self.tmp / "qsbar"
        shutil.copytree(REPO / "qsbar", target, dirs_exist_ok=True)
        shutil.copy(REPO / "tests/qml/TextTest.qml", target / "shell.qml")
        # Its window is not in reach from outside.
        overlay = target / "modules/TextSelection.qml"
        self.assertIn("\n    Loader {\n", overlay.read_text())
        overlay.write_text(overlay.read_text().replace("\n    Loader {\n", "\n    property alias window: loader.item\n\n    Loader {\n        id: loader\n\n", 1))
        output = self.launch(target / "shell.qml", TEST_STEPS=json.dumps(steps), **self.wayland)
        self.assertNotRegex(output, r"(Type|Range|Reference)Error")
        return [None if state == "closed" else json.loads(state) for state in re.findall(r"TEXT (.*)$", output, re.M)]

    def copied(self):
        path = self.tmp / "copied"
        self.assertTrue(path.exists(), "nothing was copied")
        text = path.read_text()
        path.unlink()
        return text

    def test_over_the_place_it_came_from(self):
        reading, read, left, both = self.use(
            self.open, self.read, ["ipc", "open", "-1180,50 400x100", str(self.picture)], ["ipc", "open", "-200,50 400x100", str(self.picture)],
        )
        self.assertEqual((reading["screen"], reading["place"], reading["loaded"], reading["said"]), ("HEADLESS-1", [100, 50, 400, 100], True, "Reading…"))
        self.assertEqual((read["said"], read["selected"], read["marked"]), ("2 lines · 22 characters", "", []))
        self.assertEqual((left["screen"], left["place"], left["said"]), ("HEADLESS-2", [100, 50, 400, 100], "Reading…"))
        # Half on each one, so it goes in the middle.
        self.assertEqual(both["place"], [440, 310, 400, 100])

    def test_drag_and_copy(self):
        _, _, dragged, back, outside, copied = self.use(
            self.open, self.read, ["drag", 65, 20, 70, 65], ["drag", 100, 65, 320, 15], ["drag", -20, -20, 420, 15], ["press", "Copy"],
        )
        self.assertEqual((dragged["selected"], dragged["said"]), ("words far\n\n日本語", "2 lines · 12 characters selected"))
        # In one piece from the first word to the last one of each line.
        self.assertEqual(dragged["marked"], ["58,8,294,26", "8,58,74,24"])
        self.assertEqual(back["selected"], "far\n\n日本語 (end)")
        self.assertEqual(outside["selected"], "Two words far")
        self.assertIsNone(copied)
        self.assertEqual(self.copied(), "--copy\nTwo words far\n")

    def test_clicks(self):
        states = self.use(
            self.open, self.read, ["click", 90, 20, 1], ["click", 200, 80, 1], ["click", 90, 20, 2], ["wait"], ["click", 90, 20, 3], ["wait"], ["click", -30, 20, 1],
        )
        # On a word, away from all of them, twice, three times and outside.
        self.assertEqual([state and state["selected"] for state in states[2:]], ["words", "", "words", "words", "Two words far", "Two words far", None])
        self.assertFalse((self.tmp / "copied").exists())

    def test_keyboard(self):
        control, a, c, enter, esc = 0x04000000, 0x41, 0x43, 0x01000004, 0x01000000
        everything = "--copy\nTwo words far\n\n日本語 (end)\n"
        states = self.use(self.open, self.read, ["key", a, control], ["key", c, control])
        self.assertEqual([state and state["said"] for state in states[2:]], ["2 lines · 22 characters selected", None])
        self.assertEqual(self.copied(), everything)
        # With nothing selected Enter takes all of it, and Esc nothing.
        self.assertIsNone(self.use(self.open, self.read, ["key", enter])[-1])
        self.assertEqual(self.copied(), everything)
        self.assertIsNone(self.use(self.open, ["key", esc])[-1])
        self.assertFalse((self.tmp / "copied").exists())

    def test_one_after_the_other(self):
        table = self.words("second", *((line, x * 20, line * 3, 15, f" w{line}.{x}") for line in range(30) for x in range(20)))
        states = self.use(self.open, self.read, ["ipc", "open", "100,50 400x100", str(self.other)], self.read, ["ipc", "words", str(self.other), str(table)], ["ipc", "words", str(self.other), ""])
        # The words of the first one come late and are not the ones of the second.
        self.assertEqual([state and state["said"] for state in states[1:]], ["2 lines · 22 characters", "Reading…", "Reading…", f"30 lines · {len(''.join(f' w{line}.{x}' for line in range(30) for x in range(20))) - 30} characters", None])

    def test_a_picture_bigger_than_the_screen(self):
        self.picture.write_bytes(b"P6 2560 1440 255\n" + bytes(2560 * 1440 * 3))
        x, y, width, height = self.use(["ipc", "open", "", str(self.picture)])[0]["place"]
        self.assertAlmostEqual(width / height, 2560 / 1440, 2)
        self.assertGreater(min(x, y), 50)


class TextLanguages(Qml):
    """The Text Recognition page, with a curl that has only some of the files."""

    def setUp(self):
        super().setUp()
        self.system, self.own = self.tmp / "tessdata", self.home / ".local/share/tessdata"
        self.system.mkdir()
        for code in ("eng", "osd"):
            (self.system / f"{code}.traineddata").touch()
        self.stub("tesseract", "exit 0\n")
        self.stub("curl", f"""echo "$@" >> "{self.tmp}/asked"
while [ "$1" != -o ]; do shift; done
printf '\\r### 50.0%%' >&2
sleep ${{SLOW:-0}}
echo data > "$2"
case "$3" in *por.trained*|*jpn*) ;; *) exit 22 ;; esac
""")

    def use(self, *steps, **env):
        """The languages there, * for the downloaded ones, the ones that are on, the first ones to download and the error."""
        target = self.tmp / "qsbar"
        shutil.copytree(REPO / "qsbar", target, dirs_exist_ok=True)
        shutil.copy(REPO / "tests/qml/OcrTest.qml", target / "shell.qml")
        output = self.launch(target / "shell.qml", TEST_STEPS=" ".join(steps), TESSDATA_PREFIX=str(self.system), QT_QPA_PLATFORM="offscreen", **env)
        self.assertNotIn("TypeError", output)
        return [tuple(part.strip() for part in state.split("|")) for state in re.findall(r"OCR (.*)$", output, re.M)]

    def files(self):
        return sorted(path.name for path in self.own.iterdir())

    def test_download_and_remove(self):
        there, searched, downloaded = self.use("wait", "search:português", "download:por")
        self.assertEqual(there, ("eng", "eng", "afr sqi amh", ""))
        self.assertEqual(searched, ("eng", "eng", "por", ""))
        self.assertEqual(downloaded, ("eng por*", "eng+por", "", ""))
        self.assertEqual(self.files(), ["por.traineddata"])
        self.assertIn("https://github.com/tesseract-ocr/tessdata_fast/raw/4.1.0/por.traineddata", (self.tmp / "asked").read_text())
        # The next time it is all still there. Off keeps the file and the trash deletes it.
        off, removed = self.use("switch:eng", "remove:por")
        self.assertEqual(off[:2], ("eng por*", "por"))
        self.assertEqual(removed[:2], ("eng", ""))
        self.assertEqual(self.files(), [])

    def test_two_at_once(self):
        # The second one is asked for while the first one is still on its way.
        states = self.use("search:japan", "download:jpn", "download:jpn_vert", "wait", "wait", SLOW="1.6")
        self.assertEqual([state[1] for state in states], ["eng", "eng", "eng+jpn", "eng+jpn+jpn_vert", "eng+jpn+jpn_vert"])
        self.assertEqual(self.files(), ["jpn.traineddata", "jpn_vert.traineddata"])

    def test_failed_download(self):
        self.assertEqual(self.use("search:welsh", "download:cym")[-1], ("eng", "eng", "cym", "Could not download Welsh. Check the connection and try again."))
        self.assertEqual(self.files(), [])


class VolumeKeys(Wayland):
    """The keys on a fake output at 52 %, muted. For each press: volume, muted, the toasts with their icon and how many notifications there are."""

    def setUp(self):
        super().setUp()
        self.write("hypr/hyprland/scripts/sounds.sh", f'echo "$@" >> "{self.tmp}/played"\n')
        target = self.tmp / "qsbar"
        shutil.copytree(REPO / "qsbar", target)
        shutil.copy(REPO / "tests/qml/KeysTest.qml", target / "shell.qml")
        output = self.launch(target / "shell.qml", **self.wayland)
        self.assertNotRegex(output, r"(Type|Range|Reference)Error|retainable")
        self.said = {name: rest.split(";") for name, rest in re.findall(r"STATE (\w+);(.*)$", output, re.M)}

    def test_presses(self):
        low, high, off = "f027", "f028", "f026"
        for name, expected in (
            ("up", ["57", "false", f"Volume: 57% {high}", "0"]),
            # 30 at once, as with the key held: one step.
            ("held", ["62", "false", f"Volume: 62% {high}", "0"]),
            ("ceiling", ["100", "false", f"Volume: 100% {high}", "0"]),
            # Set on the panel, which goes past the ceiling of the keys.
            ("above", ["120", "false", f"Volume: 120% {high}", "0"]),
            ("below", ["115", "false", f"Volume: 115% {high}", "0"]),
            ("floor", ["0", "false", f"Volume: 0% {off}", "0"]),
            ("mute", ["0", "true", f"Volume: Muted {off}", "0"]),
            ("microphone", ["0", "false", "Microphone: 0% f130", "0"]),
            ("nothing", ["0", "false", "Microphone: 0% f130", "0"]),
            ("quiet", ["5", "false", "", "0"]),
        ):
            with self.subTest(press=name):
                self.assertEqual(self.said[name], expected)
        self.assertTrue((self.tmp / "played").exists(), "no sound")
        self.assertIn("--volume\n", (self.tmp / "played").read_text())


class Lights(Wayland):
    """The keys and one slider, on the backlight of a laptop and a monitor that counts to 50. For each step: the level of each screen, the toast and what is wrong."""

    def setUp(self):
        super().setUp()
        self.asked = self.tmp / "asked"
        self.asked.touch()
        self.light = self.tmp / "backlight"
        self.monitor = self.tmp / "monitor"
        self.stub("brightnessctl", f"""echo "brightnessctl $*" >> "{self.asked}"
[ -e "{self.light}" ] || exit 1
[ "$4" != set ] || echo "${{5%\\%}}" > "{self.light}"
echo "intel_backlight,backlight,100,$(cat "{self.light}")%,200"
""")
        self.stub("ddcutil", f"""echo "ddcutil $*" >> "{self.asked}"
case "$*" in
"detect --terse") cat "{self.tmp}/monitors" ;;
"--bus 4 --terse getvcp 10" | "--bus 4 --skip-ddc-checks --terse getvcp 10") echo "VCP 10 C $(cat "{self.monitor}") 50" ;;
"--bus 4 --skip-ddc-checks --noverify setvcp 10 "*) sleep 0.2; echo "$7" > "{self.monitor}" ;;
"--bus 7 --terse getvcp 10") echo "VCP 10 ERR" ;;
*) exit 1 ;;
esac
""")
        (self.tmp / "monitors").write_text("""Invalid display
   I2C bus:          /dev/i2c-2
   DRM_connector:    card1-eDP-1
   Monitor:          BOE:NE140:

Display 1
   I2C bus:          /dev/i2c-4
   DRM connector:    card1-HEADLESS-1
   drm_connector_id: 787
   Monitor:          AOC:24G2W1G3-:QQLN8XA000009

Display 2
   I2C bus:          /dev/i2c-7
   DRM_connector:    card1-HDMI-A-1
   Monitor:          XYZ:Projector:1
""")
        (self.tmp / "i2c-4").touch()
        # Whose picture can be darkened, and what was asked for. The real one is in test_darken.
        self.pictures = self.tmp / "pictures"
        self.pictures.touch()
        self.stub("python3", f"""case $1 in *darken.py) ;; *) exit 1 ;; esac
cat "{self.pictures}"
[ "$2" != --list ] || {{ echo "list" >> "{self.asked}"; exit 0; }}
trap 'echo "darken no more" >> "{self.asked}"; exit' TERM
while IFS= read -r line; do echo "darken $line" >> "{self.asked}"; done
""")

    def darkened(self):
        return [line for line in self.asked.read_text().splitlines() if line.startswith("darken")]

    def use(self, *steps, light="50", monitor="20", swaps=(), **settings):
        for file, level in ((self.light, light), (self.monitor, monitor)):
            file.unlink(missing_ok=True)
            if level is not None:
                file.write_text(level + "\n")
        target = self.copy("BrightnessTest.qml", **settings)
        service = target / "services/Brightness.qml"
        for old, new in (("/dev/i2c-*", f"{self.tmp}/i2c-*"), *swaps):
            self.swap(service, old, new)
        output = self.launch(target / "shell.qml", TEST_STEPS=" ".join(steps), TEST_MONITOR=str(self.monitor), **self.wayland)
        self.assertNotRegex(output, r"(Type|Range|Reference)Error")
        return [tuple(state.split(";")[1:]) for state in re.findall(r"STATE (.*)$", output, re.M)]


class BrightnessKeys(Lights):
    def test_the_keys_move_both(self):
        start, up, held = self.use("up", "hold")
        self.assertEqual(start, ("Built-in display=50 24G2W1G3=40", "", ""))
        self.assertEqual(up, ("Built-in display=60 24G2W1G3=50", "Brightness: 60%", ""))
        # 30 at once, as with the key held: one step.
        self.assertEqual(held[0], "Built-in display=50 24G2W1G3=40")
        self.assertEqual((self.light.read_text(), self.monitor.read_text()), ("50\n", "20\n"))

    def test_from_the_bottom_and_back(self):
        states = self.use("down", "up", light="5", monitor="2")
        self.assertEqual([state[0] for state in states], ["Built-in display=5 24G2W1G3=4", "Built-in display=1 24G2W1G3=1", "Built-in display=10 24G2W1G3=10"])

    def test_the_slider_moves_only_its_screen(self):
        self.assertEqual(self.use("drag:37")[-1][0], "Built-in display=50 24G2W1G3=37")
        sets = [line for line in self.asked.read_text().splitlines() if "setvcp" in line]
        # The values in between are not worth the time of a monitor.
        self.assertEqual(sets, ["ddcutil --bus 4 --skip-ddc-checks --noverify setvcp 10 19"])

    def test_swapped_keys_from_the_first_press(self):
        self.write("hypr/hyprland/input.lua", '-- qsbar-input: {"kb_layout":"br","invert_brightness_keys":true}\n')
        self.assertEqual(self.use("up")[-1][0], "Built-in display=40 24G2W1G3=30")

    def test_swapping_them_in_settings_counts_at_once(self):
        for there in (False, True):
            with self.subTest(there=there):
                file = self.config / "hypr/hyprland/input.lua"
                shutil.rmtree(file.parent, ignore_errors=True)
                file.parent.mkdir(parents=True)
                if there:
                    file.write_text('-- qsbar-input: {"kb_layout":"br"}\n')
                states = self.use("up", "swap", "up", "swap", "up")
                self.assertEqual([state[0].split()[1] for state in states], ["display=50", "display=60", "display=60", "display=50", "display=50", "display=60"])

    def test_buttons_of_the_monitor(self):
        states = self.use("knob:45", "open")
        self.assertEqual([state[0].split()[-1] for state in states], ["24G2W1G3=40", "24G2W1G3=40", "24G2W1G3=90"])

    def test_a_laptop_alone_does_not_look_for_monitors(self):
        states = self.use("up", swaps=(("^(eDP|", "^(HEADLESS|eDP|"),))
        self.assertEqual(states[-1], ("Built-in display=60", "Brightness: 60%", ""))
        self.assertNotRegex(self.asked.read_text(), "ddcutil|list")

    def test_monitors_that_cannot_be_dimmed(self):
        (self.tmp / "monitors").write_text("Display 1\n   I2C bus:          /dev/i2c-7\n   Monitor:          XYZ:Projector:1\n")
        for name, swaps, picture in (
            ("silent", (), "picture"),
            ("missing", (("command -v ddcutil", "command -v ddcutil-is-not-here"),), "missing"),
            ("restart", ((f"{self.tmp}/i2c-*", f"{self.tmp}/no-i2c-*"),), "restart"),
        ):
            with self.subTest(name):
                self.pictures.write_text("")
                self.assertEqual(self.use(swaps=swaps)[0], ("Built-in display=50", "", name))
                self.pictures.write_text("HEADLESS-1\n")
                self.assertEqual(self.use(swaps=swaps)[0], ("Built-in display=50 Unknown=100", "", picture))

    def test_the_picture_goes_back_to_normal_once_the_light_changes(self):
        self.stub("hyprctl", f'echo "hyprctl $*" >> "{self.asked}"\n')
        self.pictures.write_text("HEADLESS-1\n")
        saved = {"HEADLESS-1 Unknown": 70, "DP-9 Another": 40}
        # From before, when it was all the screens at once, and from when this monitor did not answer.
        self.assertEqual(self.use("up", light=None, gammaBrightness=70, darkenedScreens=saved)[-1], ("24G2W1G3=50", "Brightness: 50%", ""))
        self.assertIn("hyprctl hyprsunset gamma 100\n", self.asked.read_text())
        self.assertEqual(self.darkened(), ["darken HEADLESS-1=70", "darken no more"])
        self.assertEqual(self.kept(), {"DP-9 Another": 40})

    def kept(self):
        return json.loads(self.settings_file(self.tmp / "qsbar/shell.qml").read_text())["darkenedScreens"]


class DarkPictures(Lights):
    """A laptop at work: its own light, and a second monitor that does not answer. To sway every model is "Unknown"."""

    monitors = 2
    laptop = (("^(eDP|", "^(HEADLESS-1|eDP|"),)

    def setUp(self):
        super().setUp()
        (self.tmp / "monitors").write_text("Invalid display\n   I2C bus:          /dev/i2c-7\n   DRM connector:    card1-HEADLESS-2\n   Monitor:          XYZ:Office:1\n")
        self.pictures.write_text("HEADLESS-1\nHEADLESS-2\n")

    def test_the_keys_move_both(self):
        states = self.use("down", "down", "up", swaps=self.laptop)
        self.assertEqual([state[0] for state in states], [f"Built-in display={light} Unknown={picture}" for light, picture in ((50, 100), (40, 90), (30, 80), (40, 90))])
        self.assertEqual({state[2] for state in states}, {"picture"})
        self.assertEqual(self.darkened()[:3], ["darken HEADLESS-2=90", "darken HEADLESS-2=80", "darken HEADLESS-2=90"])

    def test_the_slider_moves_only_its_screen(self):
        states = self.use("drag:37", "drag:3", "drag:100", swaps=self.laptop)
        # Never so dark that nobody finds the way back.
        self.assertEqual([state[0].split("=")[-1] for state in states], ["100", "37", "10", "100"])
        self.assertEqual({state[0].split()[1] for state in states}, {"display=50"})
        self.assertEqual(self.darkened()[:2], ["darken HEADLESS-2=37", "darken HEADLESS-2=10"])
        # Nothing stays behind for a picture that is as it always is.
        self.assertEqual(self.darkened()[-1], "darken no more")

    def test_as_dark_as_it_was_left(self):
        saved = {"HEADLESS-2 Unknown": 60, "HEADLESS-2 Projector": 20}
        states = self.use("up", swaps=self.laptop, darkenedScreens=saved)
        self.assertEqual([state[0].split()[-1] for state in states], ["Unknown=60", "Unknown=70"])
        self.assertEqual(self.darkened()[:2], ["darken HEADLESS-2=60", "darken HEADLESS-2=70"])
        # Asking for a monitor twice makes Hyprland refuse it to everyone.
        self.assertNotIn("list", self.asked.read_text())

    def test_without_any_light_there_are_the_pictures(self):
        (self.tmp / "monitors").write_text("")
        self.assertEqual(self.use("down", light=None)[-1], ("Unknown=90 Unknown=90", "Brightness: 90%", "picture"))
        self.assertEqual(sorted(self.darkened()[-1].split()), ["HEADLESS-1=90", "HEADLESS-2=90", "darken"])


class ShortcutNames(Qml):
    def listed(self, user_lua=None):
        """What Settings shows, as { list: { keys: name } }."""
        shutil.copytree(REPO / "hypr", self.config / "hypr", dirs_exist_ok=True)
        if user_lua is not None:
            self.write("hypr/hyprland/user.lua", user_lua)
        output = self.launch(self.copy("ShortcutsTest.qml") / "shell.qml", QT_QPA_PLATFORM="offscreen")
        found = {"SHORTCUT": {}, "YOURS": {}, "WELCOME": {}}
        for where, keys, name in re.findall(r"(SHORTCUT|YOURS|WELCOME) (.*?)=(.*)$", output, re.M):
            found[where][keys] = name
        return found

    def test_every_shortcut_has_a_name(self):
        names = self.listed()["SHORTCUT"]
        self.assertEqual(names["Volume Up"], "Increase volume")
        self.assertEqual(names["Super + I"], "Toggle settings")
        self.assertEqual([name for name in names.values() if "(" in name and '"' in name], [])

    def test_the_welcome_teaches_keys_that_exist(self):
        found = self.listed()
        self.assertGreater(len(found["WELCOME"]), 5)
        self.assertEqual([keys for keys in found["WELCOME"] if keys not in found["SHORTCUT"]], [])

    def test_mine_are_there_too(self):
        # As shipped it only has examples.
        self.assertEqual(self.listed()["YOURS"], {})
        found = self.listed(
            """hl.bind("super + shift + F9", hl.dsp.exec_cmd("kitty -1 ncdu")) -- how full the disk is
-- hl.bind("SUPER + F8", hl.dsp.exec_cmd("nothing"))
hl.unbind("SUPER + O")
hl.unbind("SUPER + Q") -- closed it by accident
hl.bind("SUPER + O", hl.dsp.exec_cmd("mpv"))
"""
        )
        self.assertEqual(found["YOURS"], {"Super + Shift + F9": "kitty -1 ncdu", "Super + O": "mpv"})
        self.assertEqual(found["SHORTCUT"]["Super + O"], "mpv")
        self.assertNotIn("Super + Q", found["SHORTCUT"])
        self.assertIn("Super + I", found["SHORTCUT"])


class DesktopPictures(Wayland):
    """The pictures of the repo and none of mine, on a fake awww that keeps what each screen shows in a file."""

    BLACK = "color: 000000"

    def setUp(self):
        super().setUp()
        self.shell = self.copy("WallpaperTest.qml") / "shell.qml"
        self.folder = self.config / "wallpapers"
        self.folder.mkdir()
        for name in ("Zebra.jpg", "notes.txt", "my dog.png", "Clip.gif"):
            (self.folder / name).touch()
        self.dog, self.zebra = f"{self.folder}/my dog.png", f"{self.folder}/Zebra.jpg"
        self.screens = self.tmp / "screens"
        self.screens.mkdir()
        self.asked = self.tmp / "asked"
        # Not up yet the first time the screens are filled, like at login. The bar also asks for itself, before or after that.
        self.stub(
            "awww",
            f"""if [ ! -e "{self.tmp}/up" ] && grep -aqs fill-wallpaper /proc/$PPID/cmdline; then
    touch "{self.tmp}/up"
    exit 1
fi
cd "{self.screens}"
if [ "$1" = query ]; then
    for screen in *; do echo ": $screen: 1920x1080, scale: 1, currently displaying: $(cat "$screen")"; done
    exit 0
fi
picture=$2
while [ "$1" != --outputs ]; do shift; done
echo "$2 $picture" >> "{self.asked}"
for screen in $(echo "$2" | tr , " "); do echo "image: $picture" > "$screen"; done
""",
        )

    def show(self, **screens):
        """HEADLESS-1 and so on, with what is on it before the bar opens."""
        for number, picture in screens.items():
            (self.screens / f"HEADLESS-{number[1:]}").write_text(picture if picture.startswith("color") else f"image: {picture}")

    def cached(self, screen):
        path = self.tmp / "cache/awww/0.12.1" / screen
        path.parent.mkdir(parents=True, exist_ok=True)
        path.touch()

    def changes(self, **env):
        """What awww was told, in order."""
        self.output = self.launch(self.shell, **{**self.wayland, "SWAYSOCK": self.sway_env["SWAYSOCK"], **env})
        return self.asked.read_text().splitlines() if self.asked.exists() else []

    def test_the_first_login_gets_a_picture(self):
        self.show(_1=self.BLACK)
        self.assertEqual(self.changes(), [f"HEADLESS-1 {self.dog}"])

    def test_the_picture_i_chose_stays(self):
        # awww only has it back on the screen a moment later.
        self.show(_1=self.BLACK)
        self.cached("HEADLESS-1")
        subprocess.Popen(["sh", "-c", f'sleep 1.5; echo "image: {self.zebra}" > "{self.screens}/HEADLESS-1"'])
        self.assertEqual(self.changes(TEST_WAIT="3000"), [])

    def test_a_picture_that_does_not_come_back(self):
        self.show(_1=self.BLACK)
        self.cached("HEADLESS-1")
        self.assertEqual(self.changes(TEST_WAIT="7000"), [f"HEADLESS-1 {self.dog}"])

    def test_a_color_of_mine_stays(self):
        self.show(_1="color: 202020")
        self.assertEqual(self.changes(), [])

    def test_an_empty_folder(self):
        shutil.rmtree(self.folder)
        self.show(_1=self.BLACK)
        self.assertEqual(self.changes(), [])

    def test_a_new_monitor_gets_the_one_of_the_other(self):
        self.show(_1=self.zebra, _2=self.BLACK)
        self.assertEqual(self.changes(TEST_PLUG="yes", TEST_WAIT="3000"), [f"HEADLESS-2 {self.zebra}"])

    def test_one_after_the_other(self):
        self.show(_1=self.dog, _2=self.zebra)
        # Never the GIF, and each screen goes on from its own.
        first, second = {f"HEADLESS-1 {self.zebra}", f"HEADLESS-2 {self.dog}"}, {f"HEADLESS-1 {self.dog}", f"HEADLESS-2 {self.zebra}"}
        changes = self.changes(TEST_NEXT="2", TEST_WAIT="3000")
        self.assertEqual([set(changes[:2]), set(changes[2:])], [first, second])

    def test_screens_with_the_same_picture_stay_together(self):
        self.show(_1=self.dog, _2=self.dog)
        self.assertEqual(self.changes(TEST_NEXT="1"), [f"HEADLESS-1,HEADLESS-2 {self.zebra}"])

    def test_random_is_never_the_same_one(self):
        (self.folder / "Third.jpg").touch()
        self.show(_1=self.dog)
        pictures = [self.dog] + [line.split(" ", 1)[1] for line in self.changes(TEST_NEXT="6", TEST_SHUFFLE="yes", TEST_WAIT="5500")]
        self.assertEqual(len(pictures), 7)
        self.assertEqual([now for now, then in zip(pictures[1:], pictures) if now == then], [])

    def test_from_a_picture_that_is_not_in_the_folder(self):
        self.show(_1="/somewhere/else.jpg")
        self.assertEqual(self.changes(TEST_NEXT="1"), [f"HEADLESS-1 {self.zebra}"])

    def test_by_itself(self):
        # A clock that ticks each second, not to wait for the minute.
        self.swap(self.shell.parent / "services/Wallpaper.qml", "SystemClock.Minutes", "SystemClock.Seconds")
        self.show(_1=self.dog)
        self.assertEqual(self.changes(TEST_EVERY="30", TEST_PASSED="10", TEST_WAIT="2500"), [])
        self.assertEqual(self.changes(TEST_EVERY="0", TEST_PASSED="9000", TEST_WAIT="2500"), [])
        # Only once, as the wait starts over.
        self.assertEqual(self.changes(TEST_EVERY="30", TEST_PASSED="31", TEST_WAIT="3500"), [f"HEADLESS-1 {self.zebra}"])

    def test_when_it_is_time(self):
        self.show(_1=self.dog)
        self.changes()
        self.assertEqual(
            dict(re.findall(r"DUE (.*)=(\w+)", self.output)),
            {"soon": "false", "on time": "true", "clock set back": "true", "not yet": "false", "same day": "false", "next day": "true"},
        )


class NightLight(Qml):
    def light(self, zone="America/Sao_Paulo", late=0, clock="America/Sao_Paulo", **settings):
        """What the test tells, and what hyprsunset was told."""
        target = self.copy("NightLightTest.qml", **settings)
        place = self.tmp / "localtime"
        place.unlink(missing_ok=True)
        place.symlink_to(f"/usr/share/zoneinfo/{zone}")
        self.swap(target / "services/NightLight.qml", "/etc/localtime", str(place))
        told, count = self.tmp / "told", self.tmp / "count"
        for file in (told, count):
            file.unlink(missing_ok=True)
        self.stub("hyprctl", f'''[ "$1" = hyprsunset ] || {{ echo "[]"; exit 0; }}
echo >> "{count}"
[ "$(wc -l < "{count}")" -gt {late} ] || exit 3
echo "$2 $3" >> "{told}"
''')
        output = self.launch(target / "shell.qml", QT_QPA_PLATFORM="offscreen", TZ=clock)
        return output, [line.strip() for line in told.read_text().splitlines()] if told.exists() else ["nothing"]

    def test_is_back_at_login(self):
        # hyprsunset comes up tinted, so being off has to be said too, and it may only listen after the bar is open.
        self.assertEqual(self.light(late=2, nightLightEnabled=True, nightLightTemperature=3500)[1][0], "temperature 3500")
        self.assertEqual(self.light(late=2, nightLightEnabled=False)[1][0], "identity")

    def test_the_sun(self):
        output, _ = self.light()
        sun = {name: [datetime.fromisoformat(time) for time in times.split()] for name, times in re.findall(r"SUN (.*?)=(.*)", output)}
        known = {
            "London": ("2026-06-21T03:43Z", "2026-06-21T20:21Z"),
            "New York": ("2026-12-21T12:16Z", "2026-12-21T21:31Z"),
            "Sydney": ("2026-12-20T18:41Z", "2026-12-21T09:05Z"),
        }
        for name, times in known.items():
            for calculated, time in zip(sun[name], times):
                self.assertLess(abs((calculated - datetime.fromisoformat(time)).total_seconds()), 240, f"{name}: {calculated}")
        # Where it is up all day, or not at all.
        self.assertGreater((sun["Tromso"][1] - sun["Tromso"][0]).total_seconds(), 23 * 3600)
        self.assertLess((sun["Tromso dark"][1] - sun["Tromso dark"][0]).total_seconds(), 3600)

    def test_the_schedule(self):
        output, _ = self.light()
        hours = {name: [int(minute) for minute, on in re.findall(rf"HOUR {name} (\d+)=(\w+)", output) if on == "true"] for name in ("1200-420", "480-600")}
        self.assertEqual(hours, {"1200-420": [0, 419, 1200, 1439], "480-600": [480, 599]})
        self.assertEqual(
            re.findall(r"LIGHT (.*)=(\w+)", output),
            [
                ("picked at night", "true"),
                ("turned off by hand", "false"),
                ("the night after", "true"),
                ("picked by day", "false"),
                ("turned on by hand", "true"),
                ("schedule off", "true"),
            ],
        )

    def test_where_the_computer_is(self):
        # An old name of a time zone, which is not in the table, and one that is nowhere.
        for zone, place in (("America/Sao_Paulo", "America/Sao_Paulo"), ("America/Buenos_Aires", "America/Argentina/Buenos_Aires"), ("Europe/Oslo", "Europe/Oslo"), ("Etc/UTC", "")):
            with self.subTest(zone=zone):
                output, _ = self.light(zone, clock=zone)
                name, sunset, sunrise = re.search(r"PLACE (.*)\|(.*)\|(.*)", output).groups()
                self.assertEqual(name, place)
                self.assertLess(sunrise, sunset)
                self.assertIn("DARK true", output)
                if not place:
                    self.assertEqual((sunset, sunrise), ("18:00", "06:00"))


class NewVersions(Qml):
    """Settings on a computer that installed the dots from a clone, and what came out later."""

    def git(self, *args, where=None):
        env = {f"GIT_{who}_{what}": "a@b" for who in ("AUTHOR", "COMMITTER") for what in ("NAME", "EMAIL")}
        return self.run_ok(["git", "-c", "init.defaultBranch=main", *args], cwd=where or self.origin, env=self.env(**env)).strip()

    def commit(self, *titles):
        for title in titles:
            self.git("commit", "-q", "--allow-empty", "-m", title)

    def setUp(self):
        super().setUp()
        self.origin, self.clone = self.tmp / "origin", self.tmp / "my dots"
        self.origin.mkdir()
        self.git("init", "-q")
        self.commit("feat: before all")
        self.installed = self.git("rev-parse", "HEAD")
        self.git("clone", "-q", str(self.origin), str(self.clone))
        self.state = self.tmp / "state/my-dots/installed"
        self.state.parent.mkdir(parents=True)
        self.state.write_text(f"{self.installed}\n{self.clone}\n")
        self.shell = self.copy("UpdatesTest.qml") / "shell.qml"

    def updates(self, hours=48, **env):
        output = self.launch(self.shell, QT_QPA_PLATFORM="offscreen", TEST_HOURS=str(hours), **env)
        return json.loads(re.search(r"UPDATES (.*)", output).group(1))

    def test_what_is_new(self):
        self.commit("feat(bar): move the clock", "fix!: say it", "ci: run faster", "docs: fix a typo", "Something else")
        found = self.updates()
        self.assertEqual(found["changes"], ["|Something else", "fix|Say it", "feat|Move the clock"])
        self.assertTrue(self.installed.startswith(found["version"]) and found["version"])
        self.assertEqual((found["problem"], found["asked"]), ("", True))

    def test_nothing_new(self):
        self.commit("test: cover it")
        self.assertEqual((found := self.updates())["changes"], [], found)
        self.assertEqual(found["problem"], "")

    def test_downloaded_but_not_installed(self):
        self.commit("feat: new")
        self.git("pull", "-q", where=self.clone)
        self.assertEqual(self.updates(hours=1)["changes"], ["feat|New"])

    def test_once_a_day(self):
        self.commit("feat: new")
        self.assertEqual(self.updates(hours=1)["changes"], [])
        self.assertEqual(self.updates(hours=21)["changes"], ["feat|New"])

    def test_not_when_i_said_no(self):
        self.commit("feat: new")
        found = self.updates(TEST_CHECK="no")
        self.assertEqual((found["changes"], found["version"]), ([], ""))

    def test_offline(self):
        self.commit("feat: new")
        self.updates()
        self.origin.rename(self.tmp / "gone")
        found = self.updates()
        # What it already knew is still there, and it tries again the next time.
        self.assertEqual((found["changes"], found["problem"], found["asked"]), (["feat|New"], "offline", False))

    def test_what_is_wrong(self):
        self.git("checkout", "-q", "--detach", where=self.clone)
        self.assertEqual(self.updates()["problem"], "branch")
        self.git("checkout", "-q", "main", where=self.clone)
        self.state.write_text(f"{'0' * 40}\n{self.clone}\n")
        self.assertEqual(self.updates()["problem"], "unknown")
        shutil.rmtree(self.clone)
        self.assertEqual(self.updates()["problem"], "gone")
        self.state.unlink()
        self.assertEqual(self.updates()["problem"], "none")

    def test_the_button(self):
        self.commit("feat: new")
        (self.clone / "install.sh").write_text(f'#!/bin/sh\necho "$PWD $*" > "{self.tmp}/ran"\n')
        (self.clone / "install.sh").chmod(0o755)
        self.stub("kitty", 'exec "$@" < /dev/null\n')
        self.updates(TEST_INSTALL="yes")
        deadline = time.monotonic() + 5
        while not (ran := self.tmp / "ran").exists() or not ran.read_text():
            self.assertLess(time.monotonic(), deadline, "nothing was opened")
            time.sleep(0.05)
        self.assertEqual(ran.read_text(), f"{self.clone} --upgrade\n")


class LockWallpaper(Qml):
    def shown(self, **settings):
        """The picture that the lock screen as shipped looks for, with these settings on top."""
        target = self.config / "quicklock"
        shutil.copytree(REPO / "quicklock", target, dirs_exist_ok=True)
        shipped = json.loads((target / "quicklock.json").read_text())
        (target / "quicklock.json").write_text(json.dumps({**shipped, **settings}))
        (target / "shell.qml").write_text(
            '''import QtQuick
import Quickshell
import qs.config

ShellRoot {
    // Asked for from the start, as it takes a moment to find.
    readonly property string picture: Config.wallpaper

    Timer {
        interval: 700
        running: true
        onTriggered: {
            console.log("SHOWN " + Config.wallpaper);
            console.log("RESULT ok");
            Qt.exit(0);
        }
    }
}
'''
        )
        return re.search(r"SHOWN (.*)$", self.launch(target / "shell.qml", QT_QPA_PLATFORM="offscreen"), re.M).group(1)

    def test_the_one_of_the_desktop_until_there_is_another(self):
        desktop, mine = self.home / "my desktop.jpg", self.home / "mine.jpg"
        for picture in (desktop, mine):
            picture.touch()
        self.stub("awww", f'echo ": DP-1: 1920x1080, scale: 1, currently displaying: image: {desktop}"\necho ": DP-2: 1920x1080, scale: 1, currently displaying: image: /other.jpg"\n')
        self.assertEqual(self.shown(), f"file://{desktop}")
        self.assertEqual(self.shown(wallpaper="~/mine.jpg"), f"file://{mine}")
        # What quicklock.json used to come with, a picture that only I have.
        self.assertEqual(self.shown(wallpaper="~/Pictures/wallpapers/gone.png"), f"file://{desktop}")

    def test_no_picture_anywhere(self):
        self.stub("awww", 'echo ": DP-1: 1920x1080, scale: 1, currently displaying: color: 000000"\n')
        self.assertEqual(self.shown(), "")


class LoginAlone(Wayland):
    def test_the_login_screen_does_not_wake_the_portal(self):
        """On a session bus with a portal that only takes note of being started."""
        services = self.tmp / "services"
        services.mkdir()
        self.stub("portal", f'touch "{self.tmp}/woken"\n')
        (services / "portal.service").write_text(f"[D-BUS Service]\nName=org.freedesktop.portal.Desktop\nExec={self.bin}/portal\n")
        conf = self.tmp / "bus.conf"
        conf.write_text(
            f'''<busconfig><type>session</type><listen>unix:path={self.tmp}/bus</listen><servicedir>{services}</servicedir>
<policy context="default"><allow send_destination="*"/><allow eavesdrop="true"/><allow own="*"/></policy></busconfig>'''
        )
        bus = subprocess.Popen(["dbus-daemon", f"--config-file={conf}", "--nofork"], env=self.env())
        self.addCleanup(self.stop, bus)
        deadline = time.monotonic() + 10
        while not (self.tmp / "bus").exists():
            self.assertLess(time.monotonic(), deadline, "dbus-daemon did not start")
            time.sleep(0.05)
        env = self.env(QT_QUICK_BACKEND="software", XDG_CURRENT_DESKTOP="Hyprland", DBUS_SESSION_BUS_ADDRESS=f"unix:path={self.tmp}/bus", QUICKGREET_DIR=str(self.tmp / "greeter"), **self.wayland)
        log = self.tmp / "greeter.log"
        with open(log, "w") as out:
            greeter = subprocess.Popen(["sh", str(REPO / "quickgreet/quickgreet"), "--no-color"], env=env, stdout=out, stderr=out)
        self.addCleanup(self.stop, greeter)
        while "Configuration Loaded" not in log.read_text():
            self.assertLess(time.monotonic(), deadline + 20, log.read_text())
            time.sleep(0.1)
        time.sleep(1.5)
        self.assertIsNone(greeter.poll(), log.read_text())
        self.assertFalse((self.tmp / "woken").exists(), "the portal was started")


class WallpaperFolder(Qml):
    def open(self, folder=""):
        target = self.tmp / "qsbar"
        shutil.copytree(REPO / "qsbar", target, dirs_exist_ok=True)
        shutil.copy(REPO / "tests/qml/FolderTest.qml", target / "shell.qml")
        shutil.rmtree(self.tmp / "state", ignore_errors=True)
        output = self.launch(target / "shell.qml", TEST_FOLDER=folder, QT_QPA_PLATFORM="offscreen")
        self.assertNotIn("TypeError", output)
        return {key: re.search(rf"{key} (.*)$", output, re.M).group(1).strip() for key in ("IMAGES", "NOTE", "BROWSER", "SAVED")}

    def picture(self, folder):
        folder.mkdir(parents=True, exist_ok=True)
        (folder / "w.jpg").write_bytes(b"")
        return str(folder / "w.jpg")

    def test_missing_folder_is_not_an_empty_one(self):
        (self.home / "Pictures").mkdir()
        self.assertEqual(self.open("~/pictures")["NOTE"], f"{self.home}/pictures does not exist.")
        self.assertEqual(self.open("~/Pictures")["NOTE"], f"No images in {self.home}/Pictures.")

    def test_relative_folder(self):
        self.assertIn("is not a full path", self.open("Pictures")["NOTE"])

    def test_default_is_where_the_installer_puts_them(self):
        shipped = REPO / "wallpapers"
        self.assertTrue(shipped.is_dir())
        picture = self.picture(self.config / shipped.name)
        self.assertEqual(self.open()["IMAGES"], picture)

    def test_home_can_be_written_in_any_way(self):
        in_home, in_folder = self.picture(self.home), self.picture(self.home / "Pictures")
        for text, expected in (("~", in_home), ("$HOME", in_home), ("${HOME}/Pictures", in_folder), ("$HOME/Pictures", in_folder), ("~/Pictures", in_folder)):
            with self.subTest(text=text):
                self.assertEqual(self.open(text)["IMAGES"], expected)

    def test_picker_opens_inside_settings_and_saves(self):
        (self.home / "Pictures").mkdir()
        self.stub("python3", f'touch "{self.tmp}/outside"\n')
        # A folder that is not there opens at the closest one that is.
        state = self.open("~/Pictures/nothing/here")
        self.assertEqual((state["BROWSER"], state["SAVED"]), (f"{self.home}/Pictures", "~/Pictures"))
        self.assertFalse((self.tmp / "outside").exists(), "an external picker was opened")


class GreeterKeyboard(Qml):
    def greeter(self, text=None, **env):
        folder = self.tmp / "greeter"
        folder.mkdir(exist_ok=True)
        if text is not None:
            (folder / "keyboard").write_text(text)
        out = self.run_ok(
            ["lua", str(REPO / "tests/greeter.lua"), str(REPO / "quickgreet/hyprland.lua")],
            env=self.env(QUICKGREET_DIR=str(folder), QUICKGREET_KB_LAYOUT="br", QUICKGREET_KB_VARIANT="abnt2"),
        )
        return out.rstrip("\n")

    def pick(self, folder):
        target = self.tmp / "qsbar"
        shutil.copytree(REPO / "qsbar", target, dirs_exist_ok=True)
        shutil.copy(REPO / "tests/qml/InputTest.qml", target / "shell.qml")
        (self.config / "hypr/hyprland").mkdir(parents=True, exist_ok=True)
        return self.launch(target / "shell.qml", TEST_ACTION="layout", QT_QPA_PLATFORM="offscreen", QUICKGREET_DIR=str(folder))

    def test_layout_picked_in_settings_reaches_the_login_screen(self):
        self.assertEqual(self.greeter(), "br|abnt2")
        self.pick(self.tmp / "greeter")
        self.assertEqual(self.greeter(), "de|neo")

    def test_without_quickgreet_the_layout_is_still_saved(self):
        self.pick("/proc/nowhere")
        self.assertIn('kb_layout = "de"', (self.config / "hypr/hyprland/input.lua").read_text())

    def test_empty_variant(self):
        self.assertEqual(self.greeter("layout=us\nvariant=\n"), "us|")

    def test_a_broken_file_falls_back(self):
        for text in ("", "layout=\nvariant=\n", "layout=us", 'layout=us"; os.exit()\nvariant=\n', "os.exit(1)\n", "x" * 9999):
            with self.subTest(text=text[:40]):
                self.assertEqual(self.greeter(text), "br|abnt2")


class BatteryIcon(Wayland):
    def icon(self, style="right", **supplies):
        power = self.tmp / "power"
        shutil.rmtree(power, ignore_errors=True)
        for name, files in supplies.items():
            (power / name).mkdir(parents=True)
            for file, value in files.items():
                (power / name / file).write_text(f"{value}\n")
        target = self.tmp / "qsbar"
        shutil.copytree(REPO / "qsbar", target, dirs_exist_ok=True)
        service = target / "services/Battery.qml"
        self.assertIn("/sys/class/power_supply/", service.read_text())
        service.write_text(service.read_text().replace("/sys/class/power_supply/", f"{power}/"))
        shutil.copy(REPO / "tests/qml/BatteryTest.qml", target / "shell.qml")
        output = self.launch(target / "shell.qml", TEST_STYLE=style, **self.wayland)
        return re.search(r"STATE (\w+ \w+)", output).group(1)

    @staticmethod
    def battery(status, capacity=100):
        return {"type": "Battery", "status": status, "capacity": capacity}

    def test_full_is_only_the_battery(self):
        for status in ("Full", "Charging", "Not charging"):
            with self.subTest(status=status):
                self.assertEqual(self.icon(BAT0=self.battery(status), AC={"type": "Mains", "online": 1}), "none nowhere")
        self.assertEqual(self.icon("inside", BAT0=self.battery("Full"), AC={"type": "Mains", "online": 1}), "none nowhere")

    def test_not_charging_shows_the_charger(self):
        self.assertEqual(self.icon(BAT0=self.battery("Not charging", 80), AC={"type": "Mains", "online": 1}), "plug inside")

    def test_charging_shows_the_bolt(self):
        self.assertEqual(self.icon(BAT0=self.battery("Charging", 50), AC={"type": "Mains", "online": 1}), "bolt inside")

    def test_usb_c_charger(self):
        self.assertEqual(self.icon(BAT0=self.battery("Not charging", 80), usb={"type": "USB", "online": 1}), "plug inside")

    def test_a_wireless_mouse_is_not_a_charger(self):
        self.assertEqual(self.icon(BAT0=self.battery("Discharging", 50), mouse={"type": "USB", "scope": "Device", "online": 1}), "none nowhere")

    def test_percentage_inside_moves_the_icon_out(self):
        self.assertEqual(self.icon("inside", BAT0=self.battery("Not charging", 80), AC={"type": "Mains", "online": 1}), "plug outside")
        self.assertEqual(self.icon("inside", BAT0=self.battery("Charging", 50), AC={"type": "Mains", "online": 1}), "bolt outside")


class BatteryWarnings(Qml):
    def told(self, *steps, warn=True, suspend=False, level=60):
        """The notifications and whether it suspended, after taking the battery through each "status percentage charger"."""
        power, log = self.tmp / "power", self.tmp / "log"
        log.write_text("")
        for name, files in {"BAT0": {"type": "Battery", "status": "Discharging", "capacity": level}, "AC": {"type": "Mains", "online": 0}}.items():
            (power / name).mkdir(parents=True, exist_ok=True)
            for file, value in files.items():
                (power / name / file).write_text(f"{value}\n")
        target = self.copy("WarningsTest.qml", batteryWarnings=warn, batterySuspend=suspend)
        self.swap(target / "services/Battery.qml", "/sys/class/power_supply/", f"{power}/")
        self.swap(target / "modules/BatteryWarnings.qml", "interval: 30000", "interval: 900")
        self.stub("notify-send", f'for text; do :; done\necho "$*" >> "{log}"\n')
        self.write("hypr/hyprland/scripts/power.sh", f'echo "$1" >> "{log}"\n')
        self.output = self.launch(target / "shell.qml", QT_QPA_PLATFORM="offscreen", TEST_POWER=str(power), TEST_STEPS=",".join(steps))
        self.lines = log.read_text().splitlines()
        return [int(match[1]) if (match := re.search(r"Battery at (\d+)%", line)) else line for line in self.lines]

    @staticmethod
    def draining(*levels):
        return [f"Discharging {level} 0" for level in levels]

    def test_once_at_each_line(self):
        self.assertEqual(self.told(*self.draining(50, 21, 20, 19, 20, 12, 10, 11, 10, 6, 5, 3)), [20, 10, 5])
        self.assertTrue(all("-a Battery -u critical" in line for line in self.lines), self.lines)

    def test_already_low_at_login(self):
        self.assertEqual(self.told(*self.draining(8, 7)), [8])
        # With nobody asking for it, and no icon on the bar.
        self.assertEqual(self.told(level=8), [8])
        self.assertIn("READING true", self.output)

    def test_around_the_line(self):
        self.assertEqual(self.told(*self.draining(19, 21, 19)), [19])

    def test_the_charger_starts_over(self):
        self.assertEqual(self.told("Discharging 15 0", "Charging 15 1", "Discharging 15 0"), [15, 15])

    def test_nothing_while_it_charges(self):
        self.assertEqual(self.told("Charging 8 1", "Charging 4 1", suspend=True), [])

    def test_turned_off(self):
        self.assertEqual(self.told(*self.draining(20, 10, 5), warn=False), [])
        self.assertIn("READING false", self.output)

    def test_suspends_at_the_last_line(self):
        self.assertEqual(self.told(*self.draining(6, 5), suspend=True), [6, 5, "suspend"])
        self.assertIn("Suspending in 30 seconds", self.lines[1])
        # Also without the warnings, and awake again it is my call.
        self.assertEqual(self.told(*self.draining(5, 5, 5, 5, 5, 4, 4), warn=False, suspend=True), [5, "suspend"])

    def test_the_charger_arrives_in_time(self):
        self.assertEqual(self.told("Discharging 5 0", "Charging 5 1", suspend=True), [5])

    def test_not_silenced(self):
        self.told()
        silence = re.findall(r"SILENCE (\w+) \d+ (\w+)", self.output)
        self.assertEqual(silence, [("Battery", "true"), ("Battery", "false"), ("Mail", "false")])


class Toggles(Qml):
    def test_squash_and_stretch(self):
        output = self.launch(self.copy("ToggleTest.qml") / "shell.qml", QT_QPA_PLATFORM="offscreen")
        self.assertNotIn("TypeError", output)
        frames = {}
        for step, *place in re.findall(r"KNOB (\w+) (\S+) (\S+) (\S+) (\S+)", output):
            frames.setdefault(step, []).append(tuple(float(value) for value in place))
        # It opens where it is, without moving.
        self.assertEqual(set(frames["born"]), {(23, 3, 18, 18)})
        # The size of the track and of the knob, the gap around it and the side it goes to.
        for step, track, size, gap, right in (("off", 44, 18, 3, False), ("on", 44, 18, 3, True), ("startup", 34, 14, 2, True)):
            with self.subTest(step=step):
                self.assertIn(step, frames)
                knob = frames[step]
                self.assertEqual(knob[-1], (track - gap - size if right else gap, gap, size, size))
                widths = [width for _, _, width, _ in knob]
                longest, shortest = widths.index(max(widths)), widths.index(min(widths))
                self.assertGreater(widths[longest], size * 1.25)
                self.assertLess(widths[shortest], size * 0.9)
                self.assertLess(longest, shortest)
                # Squashed against the end.
                x, _, width, _ = knob[shortest]
                self.assertAlmostEqual(x + width if right else x, track - gap if right else gap)
                for x, y, width, height in knob:
                    self.assertAlmostEqual(width * height, size * size)
                    self.assertGreaterEqual(x, gap - 0.001)
                    self.assertLessEqual(x + width, track - gap + 0.001)
                    self.assertGreaterEqual(y, 0)
        self.assertIn("LEFT null", output)


class CriticalToast(Wayland):
    """A critical notification outlines the bar and itself in red, as the one shape they are."""

    monitors = 2

    def use(self, **settings):
        target = self.copy("ToastTest.qml", barColor="#ffffff", barOpacity=1, **settings)
        self.swap(target / "modules/NotificationPopups.qml", "    LazyLoader {\n", "    property alias window: windowLoader.item\n\n    LazyLoader {\n")
        output = self.launch(target / "shell.qml", TEST_IMAGES=str(self.tmp), **self.wayland)
        self.assertNotRegex(output, r"(Type|Range|Reference)Error")
        self.pictures = {name: rest.split() for name, rest in re.findall(r"PICTURE (\w+) (.*)$", output, re.M)}
        self.frames = [tuple(float(value) for value in frame.split()) for frame in re.findall(r"FRAME (.*)$", output, re.M)]

    def drawn(self, name):
        """The places in red and the ones in white, which is the bar, and the size of the picture."""
        magic, width, height, _, pixels = (self.tmp / f"{name}.ppm").read_bytes().split(maxsplit=4)
        self.assertEqual(magic, b"P6")
        width, height = int(width), int(height)
        pixels = pixels[-width * height * 3:]
        red, white = set(), set()
        for i in range(width * height):
            r, g, b = pixels[i * 3:i * 3 + 3]
            if r - g > 50:
                red.add((i % width, i // width))
            elif min(r, g, b) > 200:
                white.add((i % width, i // width))
        return red, white, width, height

    @staticmethod
    def spread(start, inside, steps):
        reached, edge = {start}, [start]
        while edge:
            x, y = edge.pop()
            for dx, dy in steps:
                place = (x + dx, y + dy)
                if place not in reached and inside(place):
                    reached.add(place)
                    edge.append(place)
        return reached

    def assertOutlined(self, name, bar, bottom):
        """One line from side to side, below the bar and the block, with nothing of the block outside it."""
        red, white, width, height = self.drawn(name)
        straight, diagonal = [(0, 1), (1, 0), (0, -1), (-1, 0)], [(1, 1), (1, -1), (-1, 1), (-1, -1)]
        line = self.spread(min(red), red.__contains__, straight + diagonal)
        self.assertEqual({x for x, _ in line}, set(range(width)))
        self.assertEqual([y for x, y in sorted(red) if x == 300], [bar])
        self.assertEqual([y for x, y in sorted(red) if x == width - 200], [bottom])
        self.assertIn((width - 200, bottom - 1), white)
        outside = self.spread((300, height - 1), lambda place: 0 <= place[0] < width and 0 <= place[1] < height and place not in red, straight)
        self.assertEqual(outside & white, set())
        return red, width

    def test_follows_the_bar(self):
        self.use(panelRadius=7)
        red, width = self.assertOutlined("alone", 0, 64)
        self.assertEqual(width, 1280)
        # Into the corner of the screen on the left, and up between the two curves on the right.
        self.assertIn((0, 11), red)
        self.assertIn((width - 1, 11), red)
        self.assertEqual(min(y for x, y in red if x == width - 6), 2)
        self.assertNotIn((width - 20, 0), red)
        # Around the two while there are two, and gone with the critical one.
        self.assertOutlined("both", 0, 128)
        self.assertEqual(self.drawn("normal")[0], set())
        self.assertEqual(self.pictures["normal"][2], "false")

    def test_a_bar_with_round_corners(self):
        self.use(panelRadius=13, barRadius=13, outerCorners=False)
        red, _ = self.assertOutlined("alone", 13, 13 + 64)
        self.assertIn((0, 3), red)
        # Its corners are above where the toast starts.
        self.assertEqual(self.pictures["alone"][4], "-13")

    def test_a_monitor_without_the_bar(self):
        for monitor in ("HEADLESS-1", "HEADLESS-2"):
            with self.subTest(bar=monitor):
                self.use(barMonitor=monitor)
                red, _, width, _ = self.drawn("alone")
                start = 0 if self.pictures["alone"][5] == monitor else width - 380 - 2 * 12
                self.assertEqual({x for x, _ in red}, set(range(start, width)))

    def test_square_corners(self):
        self.use(panelRadius=0)
        self.assertOutlined("alone", 0, 64)

    def test_comes_down_with_the_toast(self):
        self.use()
        first = [frame for frame in self.frames if frame[0] == 1][:60]
        heights = [height for _, _, height, _ in first]
        self.assertEqual((heights[0], max(heights)), (0, 64))
        self.assertTrue(any(0 < height < 64 for height in heights), heights)
        for _, _, height, line in first:
            self.assertFalse(line > 0.5 and height < 20, f"the line is ahead of the toast\n{first}")
        # No bigger than it needs, and with room to spare only from the second one on.
        self.assertEqual(self.pictures["alone"][1], "65")

    def test_appears_in_place(self):
        # The zoom Hyprland gives to the others is from the middle of the screen for one this wide.
        rules = re.findall(r"hl\.layer_rule\(\{\n(.*?)\n\}\)", (REPO / "hypr/hyprland/rules.lua").read_text(), re.S)
        for settings, blur in (({}, True), ({"panelBlur": False}, True), ({"panelBlur": False, "barBlur": False}, False)):
            with self.subTest(settings=settings):
                self.use(**settings)
                namespace = self.pictures["alone"][3]
                mine = "\n".join(rule for rule in rules if (match := re.search(r'namespace = "(.*?)"', rule)) and re.search(match[1], namespace))
                self.assertIn('animation = "fade"', mine)
                self.assertEqual("blur = true" in mine, blur)
                self.assertNotIn("no_anim", mine)

    def test_a_card_of_its_own_keeps_its_border(self):
        self.use(notificationStyle="floating")
        self.assertEqual(self.pictures["alone"][2], "false")
        self.assertLess(int(self.pictures["alone"][0]), 500)
        self.assertTrue(self.drawn("alone")[0])


class NotificationStacks(Wayland):
    """Real notifications, over a bus of their own."""

    def setUp(self):
        super().setUp()
        address, pid = self.run_ok(["dbus-daemon", "--session", "--fork", "--print-address", "--print-pid"]).split()
        self.addCleanup(os.kill, int(pid), signal.SIGTERM)
        self.wayland["DBUS_SESSION_BUS_ADDRESS"] = address

    @staticmethod
    def send(app, summary, urgency=1, icon="", timeout=20000, transient=False, actions="[]"):
        hints = f"{{'urgency': <byte {urgency}>, 'transient': <{str(transient).lower()}>}}"
        name = "org.freedesktop.Notifications"
        return json.dumps(["gdbus", "call", "--session", "--dest", name, "--object-path", "/org/freedesktop/Notifications", "--method", f"{name}.Notify", app, "0", icon, summary, "", actions, hints, str(timeout)])

    def use(self, *steps, **settings):
        self.target = self.copy("StackTest.qml", **settings)
        output = self.launch(self.target / "shell.qml", TEST_STEPS="\n".join(steps), **self.wayland)
        self.assertNotRegex(output, r"(Type|Range|Reference)Error|Binding loop")
        return [json.loads(state) for state in re.findall(r"STATE (.*)$", output, re.M)]

    def kept(self):
        return self.settings_file(self.target / "shell.qml").with_name("notifications.json")

    def test_by_app_with_the_newest_first(self):
        states = self.use(self.send("Chat", "one"), self.send("Chat", "two"), self.send("Mail", "three"), self.send("Chat", "four"))
        self.assertEqual([state["stacks"] for state in states], [["one"], ["two,one"], ["three", "two,one"], ["four,two,one", "three"]])
        self.assertEqual([state["toasts"] for state in states], [["one+0"], ["two+1"], ["two+1", "three+0"], ["four+2", "three+0"]])
        self.assertEqual(states[-1]["count"], 4)

    def test_critical_is_never_behind(self):
        states = self.use(self.send("Chat", "one", urgency=2, timeout=0), self.send("Chat", "two"), self.send("Chat", "three", urgency=2, timeout=0))
        self.assertEqual(states[-1]["stacks"], ["three", "two", "one"])
        self.assertEqual(states[-1]["toasts"], ["one+0", "two+0", "three+0"])

    def test_opening_and_clearing_a_stack(self):
        states = self.use(self.send("Mail", "zero"), self.send("Chat", "one"), self.send("Chat", "two"), self.send("Chat", "three"), "open", "clear")
        one, two, three, opened, cleared = [state["height"] for state in states[1:]]
        # An edge shows for each one behind, but not more than two.
        self.assertEqual((two - one, three - one), (6, 12))
        self.assertGreater(opened, one * 3)
        self.assertTrue(states[4]["open"])
        self.assertEqual(states[-1]["stacks"], ["zero"])

    def test_there_again_after_a_restart(self):
        picture = self.tmp / "picture.png"
        self.use(self.send("Chat", "one", actions="['default', 'Open']"), self.send("Mail", "two", icon=str(picture)), self.send("Chat", "gone", transient=True))
        self.assertEqual(self.kept().stat().st_mode & 0o777, 0o600)
        first, second = self.use("wait", self.send("Chat", "three"))
        self.assertEqual(first["stacks"], ["two", "one"])
        # They were seen already, and what they offered to do went with the app.
        self.assertEqual((first["toasts"], first["actions"]), ([], [0, 0]))
        self.assertEqual(second["stacks"], ["three,one", "two"])
        entries = json.loads(self.kept().read_text())
        self.assertEqual([entry["summary"] for entry in entries], ["three", "two", "one"])
        # And their time is the one of when they arrived.
        entries[2]["time"] -= 3.5 * 3600 * 1000
        self.kept().write_text(json.dumps(entries))
        self.assertEqual(self.use("wait")[0]["ages"][2], "3 h")
        self.assertEqual(self.use("clear all")[0]["count"], 0)
        self.assertEqual(self.use("wait")[0]["count"], 0)

    def test_not_kept_if_i_say_so(self):
        self.use(self.send("Chat", "one"), "forget", "wait")
        self.assertEqual(self.kept().read_text().strip(), "[]")
        self.assertEqual(self.use(self.send("Chat", "two"), "wait", keepNotifications=False)[-1]["stacks"], ["two"])
        self.assertEqual(self.kept().read_text().strip(), "[]")

    def test_a_broken_file_is_no_problem(self):
        self.use("wait")
        for text in ("{", '{"a": 1}', '[null, 3, {}, {"summary": 5, "urgency": "x", "time": "y"}]'):
            with self.subTest(text):
                self.kept().write_text(text)
                states = self.use("wait", self.send("Chat", "one"))
                self.assertEqual(states[-1]["stacks"][0], "one")
                self.assertIn('"summary":"one"', self.kept().read_text())


class AllTheSettings(Qml):
    """Exports from one computer and imports into another, with the button of the page."""

    LUA = "hypr/hyprland"

    def setUp(self):
        super().setUp()
        self.stub("hyprctl", f'printf "%s\\n" "$*" >> "{self.tmp}/asked"\n')
        for name in ("gsettings", "flatpak", "pkill", "xsettingsd"):
            self.stub(name, "exit 0\n")
        self.file = self.home / "all.json"

    def computer(self, name, **settings):
        """The files of one of them, in the place of the ones that were there."""
        shutil.rmtree(self.config)
        shutil.rmtree(self.tmp / "state", ignore_errors=True)
        self.greeter = self.tmp / name
        self.greeter.mkdir(exist_ok=True)
        self.write(f"{self.LUA}/theme.lua", f'return {{\n\ticon_theme = "{name}-icons",\n\tcursor_size = 24,\n\taccent_from_bar = 0,\n}}\n')
        self.write(f"{self.LUA}/input.lua", f'-- qsbar-input: {{"kb_layout":"us","kb_variant":"{name}","repeat_rate":50}}\n')
        self.write(f"{self.LUA}/autostart.lua", f'-- qsbar-autostart: [{{"name":"App","command":"{name}-app --quiet","delay":5}}]\n')
        self.write(f"{self.LUA}/user.lua", f'hl.bind("SUPER + F9", hl.dsp.exec_cmd("{name}"))\n')
        self.write("quicklock/quicklock.json", json.dumps({"dateFormat": name, "pam": f"{name}-pam", "blur": 9}))
        (self.greeter / "quickgreet.json").write_text(json.dumps({"border": name, "wallpaper": f"/{name}.jpg"}))
        self.settings = {"accentColor": "#112233", "barMonitor": f"{name}-monitor", "trayOrder": [name], "clockShowSeconds": False, **settings}

    def use(self, *steps):
        target = self.copy("BackupTest.qml", **self.settings)
        output = self.launch(target / "shell.qml", TEST_STEPS=" ".join(steps), TEST_FILE=str(self.file), QUICKGREET_DIR=str(self.greeter), QT_QPA_PLATFORM="offscreen")
        self.assertNotRegex(output, r"(Type|Range|Reference)Error")
        saved = self.settings_file(target / "shell.qml")
        self.settings = json.loads(saved.read_text())
        return re.findall(r"SAID (.*)$", output, re.M)

    def text(self, name):
        return (self.config / self.LUA / name).read_text()

    def lock(self):
        return json.loads((self.config / "quicklock/quicklock.json").read_text())

    def test_from_one_computer_to_another_and_back(self):
        self.computer("old", panelRadius=9)
        self.assertEqual(self.use("export"), [f"Saved to {self.file}."])
        self.assertNotIn("old-monitor", self.file.read_text())

        self.computer("new", panelRadius=3)
        today = datetime.now()
        self.assertEqual(self.use("import"), [f"Imported what was saved on {today.day} {today:%B %Y}."])
        self.assertEqual((self.settings["panelRadius"], self.settings["trayOrder"], self.settings["clockShowSeconds"]), (9, ["old"], False))
        self.assertIn('icon_theme = "old-icons"', self.text("theme.lua"))
        self.assertIn('kb_variant = "old"', self.text("input.lua"))
        self.assertIn('hl.exec_cmd("old-app --quiet")', self.text("autostart.lua"))
        self.assertIn('exec_cmd("old")', self.text("user.lua"))
        self.assertEqual((self.lock()["dateFormat"], self.lock()["blur"]), ("old", 9))
        greeter = json.loads((self.greeter / "quickgreet.json").read_text())
        self.assertEqual(greeter["border"], "old")

        # What belongs to this computer stays as it was, above all what unlocks it.
        self.assertEqual((self.settings["barMonitor"], self.lock()["pam"], greeter["wallpaper"]), ("new-monitor", "new-pam", "/new.jpg"))
        # The layout is in use at once.
        self.assertIn("input:kb_variant old", (self.tmp / "asked").read_text())

    def test_undo(self):
        self.computer("old", panelRadius=9)
        self.use("export")
        self.computer("new", panelRadius=3)
        self.assertEqual(self.use("import", "undo")[-1], "The settings from before the import are back.")
        self.assertEqual((self.settings["panelRadius"], self.settings["trayOrder"], self.lock()["dateFormat"]), (3, ["new"], "new"))
        for name in ("theme.lua", "input.lua", "autostart.lua", "user.lua"):
            self.assertNotIn("old", self.text(name))
            self.assertIn("new", self.text(name))

    def test_files_that_are_not_one(self):
        self.computer("new", panelRadius=3)
        for text, said in (
            (None, f"Could not read {self.file}."),
            ("{", "That file was not made by the export here."),
            ('[{"accentColor": "#ffffff"}]', "That file was not made by the export here."),
            ('{"my-dots": 2}', "That file is from a newer version. Update first."),
        ):
            with self.subTest(text):
                self.file.write_text(text) if text else self.file.unlink(missing_ok=True)
                self.assertEqual(self.use("import"), [said])
        self.assertEqual(self.settings["panelRadius"], 3)

    def test_only_what_makes_sense_is_taken(self):
        self.computer("new", panelRadius=3)
        self.file.write_text(json.dumps({
            "my-dots": 1,
            "settings": {"panelRadius": "9", "trayOrder": "x", "accentColor": 5, "nothing": True, "objectName": "x", "barRadius": 7},
            "input": {"kb_layout": '"; os.execute("x")', "repeat_rate": 9000},
            "theme": {"icon_theme": '"; os.execute("x")', "extra": "x", "cursor_size": 32},
            "startup": [None, {"command": 5}, {"command": " mine ", "delay": 900}],
            "lock": 3, "greeter": None, "keybinds": "",
        }))
        self.assertEqual(self.use("import"), ["Imported."])
        self.assertEqual([self.settings.get(key) for key in ("panelRadius", "trayOrder", "accentColor", "nothing", "barRadius")], [3, ["new"], "#112233", None, 7])
        for name in ("theme.lua", "input.lua", "autostart.lua"):
            self.assertNotIn('os.execute("', self.text(name))
            self.run_ok(["luac", "-p", str(self.config / self.LUA / name)])
        self.assertIn('icon_theme = "new-icons"', self.text("theme.lua"))
        self.assertIn("cursor_size = 32", self.text("theme.lua"))
        self.assertIn("repeat_rate = 100", self.text("input.lua"))
        self.assertIn('"command":"mine","delay":60', self.text("autostart.lua"))
        self.assertIn('exec_cmd("new")', self.text("user.lua"))


class RightClick(Wayland):
    def click(self, icon, devices="[]"):
        target = self.tmp / "qsbar"
        shutil.copytree(REPO / "qsbar", target, dirs_exist_ok=True)
        network = target / "services/Network.qml"
        text, count = re.subn(r"property var devices: \[\]", f"property var devices: {devices}", network.read_text())
        self.assertEqual(count, 1)
        network.write_text(text)
        shutil.copy(REPO / "tests/qml/MenuTest.qml", target / "shell.qml")
        output = self.launch(target / "shell.qml", TEST_ICON=icon, **self.wayland)
        return re.search(r"MENU (.*)$", output, re.M).group(1), re.search(r"SETTINGS (.*)$", output, re.M).group(1)

    def test_bluetooth(self):
        self.assertEqual(self.click("bluetooth"), ("true Bluetooth settings", "true bluetooth"))

    def test_network(self):
        wifi, cable = '{ type: "wifi", state: "disconnected" }', '{ type: "ethernet", state: "connected" }'
        self.assertEqual(self.click("network", f"[{wifi}]"), ("true Wi-Fi settings", "true wifi"))
        self.assertEqual(self.click("network", f"[{cable}]"), ("true Network settings", "true network"))


class GtkTheme(Qml):
    """GTK 3 apps do not know the color scheme, so light and dark have to change their theme too."""

    def pick(self, scheme, theme, installed=("adw-gtk3", "adw-gtk3-dark", "WhiteSur-Dark-red", "WhiteSur-Light-red", "Nordic")):
        shutil.rmtree(self.home / ".local", ignore_errors=True)
        for name in installed:
            (self.home / f".local/share/themes/{name}/gtk-3.0").mkdir(parents=True, exist_ok=True)
        path = self.write("hypr/hyprland/theme.lua", f'return {{\n\tgtk_theme = "{theme}",\n\taccent_from_bar = 0,\n}}\n')
        for command in ("gsettings", "flatpak", "xsettingsd"):
            self.stub(command, f'echo "$*" >> "{self.tmp}/{command}.log"\n')
        target = self.tmp / "qsbar"
        shutil.copytree(REPO / "qsbar", target, dirs_exist_ok=True)
        shutil.copy(REPO / "tests/qml/ThemeTest.qml", target / "shell.qml")
        # Only the themes made here, not the ones of this computer.
        self.launch(target / "shell.qml", TEST_SCHEME=scheme, QT_QPA_PLATFORM="offscreen", XDG_DATA_DIRS=str(self.tmp / "nothing"))
        saved = path.read_text()
        self.assertIn(f'color_scheme = "{scheme}"', saved)
        return re.search(r'gtk_theme = "(.*)"', saved).group(1)

    def test_follows_light_and_dark(self):
        self.assertEqual(self.pick("prefer-dark", "adw-gtk3"), "adw-gtk3-dark")
        self.assertIn("gtk-theme adw-gtk3-dark", (self.tmp / "gsettings.log").read_text())
        self.assertEqual(self.pick("prefer-light", "adw-gtk3-dark"), "adw-gtk3")
        self.assertEqual(self.pick("default", "WhiteSur-Dark-red"), "WhiteSur-Light-red")

    def test_adwaita_has_a_dark_version(self):
        self.assertEqual(self.pick("prefer-dark", "Adwaita"), "adw-gtk3-dark")

    def test_a_theme_without_the_other_version_stays(self):
        self.assertEqual(self.pick("prefer-dark", "Nordic"), "Nordic")
        self.assertEqual(self.pick("prefer-dark", "adw-gtk3", installed=("adw-gtk3",)), "adw-gtk3")


class IconSpacing(Wayland):
    def gaps(self, size, padding):
        """The black between the drawn edges of each icon and the next one, in pixels."""
        target = self.tmp / "qsbar"
        shutil.copytree(REPO / "qsbar", target, dirs_exist_ok=True)
        volume = target / "modules/Volume.qml"
        # There is no sound card here, and the icon only shows with one.
        text, ready = re.subn(r"(property bool sinkReady): .*", r"\1: true", volume.read_text())
        text, level = re.subn(r"(property real sinkVolume): .*", r"\1: 1", text)
        self.assertEqual((ready, level), (1, 1))
        volume.write_text(text)
        shutil.copy(REPO / "tests/qml/SpacingTest.qml", target / "shell.qml")
        image = self.tmp / "bar.ppm"
        output = self.launch(target / "shell.qml", TEST_SIZE=str(size), TEST_PADDING=str(padding), TEST_IMAGE=str(image), **self.wayland)
        self.assertIn(f"ICONS {size} {padding}\n", output)
        modules = [(int(x), int(width)) for x, width in re.findall(r"MODULE (\d+) (\d+)", output)]
        self.assertEqual(len(modules), 10, output)

        magic, width, height, _, pixels = image.read_bytes().split(maxsplit=4)
        self.assertEqual(magic, b"P6")
        width, height = int(width), int(height)
        pixels = pixels[-width * height * 3:]
        light = [max(max(pixels[(y * width + x) * 3:][:3]) for y in range(height)) for x in range(width)]
        edges = []
        for x, wide in modules:
            columns = light[x:x + wide]
            drawn = [i for i, value in enumerate(columns) if value]
            self.assertTrue(drawn, f"nothing drawn at {x}")
            # A faint column at the edge is only partly covered by the icon.
            first, last = (columns[i] / max(columns) for i in (drawn[0], drawn[-1]))
            edges.append((x + drawn[0] + 1 - first, x + drawn[-1] + last))
        return [round(after[0] - before[1], 1) for before, after in zip(edges, edges[1:])]

    def test_same_gap_between_all_icons(self):
        for size, padding in ((12, 3), (12, 0), (18, 3), (14, 8)):
            with self.subTest(size=size, padding=padding):
                gaps = self.gaps(size, padding)
                # Each icon sits on whole pixels, so away from the default size both ends of a gap can be one off.
                # The same goes for the icons of another font, when Font Awesome is not installed.
                default = size == 12 and padding == 3 and "Awesome" in self.run_ok(["fc-list"])
                self.assertLessEqual(max(gaps) - min(gaps), 2 if default else 3, gaps)


class TrayDrag(Wayland):
    def drag(self, *drags, items="abcd", closed=False):
        fake = ", ".join(
            f'{{ id: "{i}", title: "{title}", tooltipTitle: "", icon: "", menu: null, onlyMenu: false, activate: () => console.log("CLICK {i}") }}'
            for i, title in (item if isinstance(item, tuple) else (item, "") for item in items)
        )
        target = self.tmp / "qsbar"
        shutil.copytree(REPO / "qsbar", target, dirs_exist_ok=True)
        layout = target / "services/TrayLayout.qml"
        real = "SystemTray.items ? SystemTray.items.values : []"
        self.assertIn(real, layout.read_text())
        layout.write_text(layout.read_text().replace(real, f"[{fake}]"))
        shutil.copy(REPO / "tests/qml/TrayTest.qml", target / "shell.qml")
        output = self.launch(target / "shell.qml", TEST_DRAGS=",".join(drags), TEST_CLOSED="1" if closed else "", **self.wayland)
        self.assertNotIn("TypeError", output)
        self.clicks = re.findall(r"CLICK (\w+)", output)
        self.shown = re.search(r"SHOWN ?(.*)$", output, re.M).group(1).strip()
        self.opened = "OPEN true" in output
        return re.search(r"FINAL (.*)$", output, re.M).group(1).strip()

    def test_reorder_is_saved(self):
        self.assertEqual(self.drag("a>in2"), "|b,c,a,d")
        self.assertEqual(self.shown, "b,c,a,d")
        self.assertEqual(self.clicks, [])
        self.assertEqual(self.drag(), "|b,c,a,d")

    def test_out_of_the_tray_and_back(self):
        self.assertEqual(self.drag("c>out0"), "c|a,b,d")
        self.assertEqual(self.drag(closed=True), "c|a,b,d")
        self.assertEqual(self.shown, "c")
        self.assertEqual(self.drag("c>in1"), "|a,c,b,d")

    def test_a_closed_app_keeps_its_place(self):
        self.drag("d>in0")
        self.assertEqual(self.drag("b>in0", items="abc"), "|b,a,c")
        self.assertEqual(self.drag(), "|d,b,a,c")

    def test_dragging_to_the_closed_tray_opens_it(self):
        self.drag("b>out0")
        self.assertEqual(self.drag("b>arrow", closed=True).split("|")[0], "")
        self.assertTrue(self.opened)

    def test_a_click_is_still_a_click(self):
        self.assertEqual(self.drag("b>click"), "|a,b,c,d")
        self.assertEqual(self.clicks, ["b"])

    def test_electron_apps_are_told_apart(self):
        apps = [("chrome_status_icon_1", "Discord"), ("chrome_status_icon_1", "Slack")]
        self.assertEqual(self.drag("Slack>out0", items=apps), "Slack|Discord")


class ScreenPreviews(Wayland):
    """The small lock and login screens in Settings."""

    def setUp(self):
        super().setUp()
        self.lock = self.config / "quicklock/quicklock.json"
        self.greet = self.tmp / "greet/quickgreet.json"
        for shell in ("quicklock", "quickgreet", "qsbar"):
            shutil.copytree(REPO / shell, self.config / shell, dirs_exist_ok=True)
        self.greet.parent.mkdir()
        shutil.copy(REPO / "quickgreet/quickgreet.json", self.greet)
        self.stub("systemd-inhibit", "exec cat\n")
        self.wayland |= {"QUICKGREET_DIR": str(self.greet.parent), "USER": "tester"}

    def write(self, file, **values):
        file.write_text(json.dumps(json.loads(file.read_text()) | values))

    def drawn(self, shell, screen):
        target = self.config / shell / "shell.qml"
        test = (REPO / "tests/qml/ScreenTest.qml").read_text().replace("LockPreview {", screen + " {")
        if shell != "qsbar":
            test = test.replace('import "root:/modules/settings"', "import qs.ui")
        target.write_text(test)
        output = self.launch(target, **self.wayland)
        self.assertNotIn("TypeError", output)
        # What each thing looks like, and its x, y, width and height.
        return sorted((look, [float(value) for value in place.split()]) for place, look in re.findall(r"DRAWN ((?:\S+ ){4})(.*)", output))

    def assertSame(self, shell, preview):
        # Again if the clock moved in between. The preview goes first, since qsbar tells the greeter its accent colour.
        for _ in range(2):
            minute = time.strftime("%M")
            copy = self.drawn("qsbar", preview)
            real = self.drawn(shell, "Surface")
            if time.strftime("%M") == minute:
                break
        self.assertGreater(len(real), 5)
        self.assertEqual([look for look, _ in real], [look for look, _ in copy])
        for (look, place), (_, copied) in zip(real, copy):
            for value, expected in zip(copied, place):
                self.assertAlmostEqual(value, expected, delta=1, msg=f"{look} is at {copied} and not at {place}")

    def use(self, page, steps):
        target = self.config / "qsbar/shell.qml"
        shutil.copy(REPO / "tests/qml/PreviewTest.qml", target)
        output = self.launch(target, TEST_PAGE=f"root:/modules/settings/{page}.qml", TEST_STEPS=steps, **self.wayland)
        self.assertNotIn("TypeError", output)
        self.tab = re.search(r"TAB (\w+)", output).group(1)
        return json.loads((self.lock if page == "LockPage" else self.greet).read_text())

    def charge(self, shell, preview):
        """Half a battery on both, as there is none here."""
        label = self.config / shell / "ui/BatteryLabel.qml"
        text = label.read_text()
        for name, value in (("present", "true"), ("percent", "50"), ("charging", "false")):
            text, count = re.subn(rf"(property \w+ {name}): .*", rf"\1: {value}", text)
            self.assertEqual(count, 1)
        label.write_text(text)
        copy = self.config / f"qsbar/modules/settings/{preview}.qml"
        copy.write_text(copy.read_text().replace("Battery.present", "true").replace("Battery.percent", "50").replace("Battery.charging", "false"))

    def test_lock_is_the_real_one(self):
        self.charge("quicklock", "LockPreview")
        # Without seconds, which would change between the two.
        for values in (
            {},
            {"clockSize": 120, "clockX": -300, "clockOffset": 100, "fieldX": 200, "fieldOffset": -90, "userX": -9000, "userOffset": 9000,
             "caffeineX": 0.25, "caffeineY": 3, "batteryX": 0.7, "batteryY": 0.4, "rounding": -1, "caffeine": False, "dateFormat": "dd.MM"},
        ):
            with self.subTest(values=values):
                self.write(self.lock, **values)
                self.assertSame("quicklock", "LockPreview")

    def test_greeter_is_the_real_one(self):
        self.charge("quickgreet", "GreeterPreview")
        # Outside greetd it adds a line about being a preview, and nobody has logged in before.
        for file, code, instead in (("config/Config.qml", "!Greetd.available", "false"), ("services/Auth.qml", "Sessions.lastUser", '"tester"')):
            path = self.config / "quickgreet" / file
            self.assertEqual(path.read_text().count(code), 1)
            path.write_text(path.read_text().replace(code, instead))
        for values in (
            {},
            {"cardPosition": "left", "theme": "nord", "border": "double", "scale": 0.8, "rounding": 12, "clockSize": 90, "cardOpacity": 0.3},
            {"cardPosition": "right", "theme": "tokyo-night", "border": "none", "showAvatar": False, "showPowerButtons": False,
             "showSessionMenu": False, "clockUse12Hour": True},
            {"cardPosition": "left", "scale": 0.8, "cardX": 0.7, "cardY": 0.6, "clockX": 0.2, "clockY": 0.8, "cornerX": 0.4, "cornerY": 9,
             "batteryX": 0, "batteryY": 0.5},
        ):
            with self.subTest(values=values):
                self.write(self.greet, **values)
                self.assertSame("quickgreet", "GreeterPreview")

    def test_themes_are_the_real_ones(self):
        def themes(file, name):
            block = re.search(name + r": \(\{(.*?)\n        \}\)", (REPO / file).read_text(), re.S).group(1)
            return {theme: dict(re.findall(r'(\w+): "(#\w+)"', colours)) for theme, colours in re.findall(r'"?([\w-]+)"?: \{(.*?)\}', block, re.S)}

        real = themes("quickgreet/config/Config.qml", "themes")
        copied = themes("qsbar/services/GreetConfig.qml", "palettes")
        self.assertEqual(len(copied), 7)
        self.assertEqual(copied, {theme: {key: colours[key] for key in colours if key not in ("warning", "danger")} for theme, colours in real.items()})

    def test_drag_on_the_lock_screen(self):
        saved = self.use("LockPage", "clock>200,-20 password>-150,60 user>0,-100")
        self.assertAlmostEqual(saved["clockX"], 200, delta=3)
        self.assertAlmostEqual(saved["clockOffset"], 320, delta=3)
        self.assertAlmostEqual(saved["fieldX"], -150, delta=3)
        self.assertAlmostEqual(saved["fieldOffset"], -40, delta=3)
        self.assertEqual(saved["userX"], 0)
        self.assertAlmostEqual(saved["userOffset"], 150, delta=3)
        self.assertEqual(self.tab, "user")

    def test_a_click_only_opens_the_settings(self):
        saved = self.use("LockPage", "password clock")
        self.assertEqual((saved["clockX"], saved["clockOffset"], saved["fieldX"], saved["fieldOffset"]), (0, 300, 0, 20))
        self.assertEqual(self.tab, "clock")

    def test_nothing_leaves_the_screen(self):
        saved = self.use("LockPage", "password>-5000,0 clock>4,0")
        self.assertEqual(saved["fieldX"], -(1280 - 254) // 2)
        self.assertEqual(saved["clockX"], 0)

    def test_the_corner_and_the_keys(self):
        saved = self.use("LockPage", "clock clock*120,80 password+Left password+Up")
        self.assertGreater(saved["clockSize"], 100)
        self.assertEqual((saved["clockX"], saved["fieldX"], saved["fieldOffset"]), (0, -1, 21))

    def assertPlace(self, saved, name, x, y):
        self.assertAlmostEqual(saved[name + "X"] * 1280, x, delta=3)
        self.assertAlmostEqual(saved[name + "Y"] * 720, y, delta=3)

    def test_drag_on_the_login_screen(self):
        saved = self.use("GreeterPage", "card>300,-90 corner>-600,400")
        self.assertPlace(saved, "card", 940, 270)
        self.assertGreater(saved["cornerY"] * 720, 400)
        # Each one on its own.
        self.assertEqual((saved["clockX"], saved["clockY"], saved["cardPosition"]), (-1, -1, "center"))
        # The avatar belongs to the card, and the card stops at the edge and at the middle.
        self.assertPlace(self.use("GreeterPage", "avatar>-9000,-9000"), "card", 154, 102)
        self.assertPlace(self.use("GreeterPage", "card>483,255"), "card", 640, 360)
        self.assertEqual(self.use("GreeterPage", "card+Right")["cardX"], 0.5008)
        self.assertLess(self.use("GreeterPage", "card card*-60,-40")["scale"], 0.9)

    def test_layouts_of_the_login_screen(self):
        saved = self.use("GreeterPage", "card>300,-90 clock>-200,300 corner>-600,400 =right")
        self.assertEqual([saved[key] for key in ("cardPosition", "cardX", "cardY", "clockX", "clockY")], ["right", -1, -1, -1, -1])
        self.assertGreater(saved["cornerY"], 0)


class EveryFileLoads(Wayland):
    def check(self, shell):
        root = REPO / shell
        # What qs opens itself is tested below.
        files = [str(p.relative_to(root)) for p in sorted(root.rglob("*.qml")) if p.name not in ("shell.qml", "shaders.qml")]
        # Quickshell only registers the folders it finds in static imports.
        folders = sorted({str(Path(f).parent).replace("/", ".") for f in files})
        test = LOAD_TEST.replace("IMPORTS", "\n".join(f"import qs.{folder}" for folder in folders))
        target = self.tmp / shell
        shutil.copytree(root, target)
        (target / "shell.qml").write_text(test)
        output = self.launch(target / "shell.qml", TEST_FILES=":".join(files), **self.wayland)
        self.assertNotIn("BROKEN", output, output)
        self.assertIn(f"RESULT {len(files)}\n", output)

    def test_qsbar(self):
        self.check("qsbar")

    def test_quicklock(self):
        self.check("quicklock")

    def test_quickgreet(self):
        self.check("quickgreet")


class ShellStarts(Wayland):
    """Opens each shell as shipped and expects it to load and still be running seconds later."""

    def check(self, shell):
        process = self.start(shell)
        time.sleep(3)
        log = self.log.read_text()
        self.assertIsNone(process.poll(), log)
        for problem in ("ReferenceError", "TypeError", "SyntaxError", "is not a type"):
            self.assertNotIn(problem, log, log)

    def test_qsbar(self):
        self.check("qsbar")

    def test_quicklock(self):
        self.check("quicklock")

    def test_quickgreet(self):
        self.check("quickgreet")

    def test_the_shaders_are_drawn_and_it_leaves(self):
        result = self.run_ok_full(
            ["timeout", "10", "qs", "--no-color", "-p", str(REPO / "qsbar/shaders.qml")],
            env=self.env(QT_QUICK_BACKEND="software", **self.wayland),
        )
        log = result.stdout + result.stderr
        self.assertIn("Configuration Loaded", log)
        self.assertNotRegex(log, r"scene.*: |ERROR", log)


if __name__ == "__main__":
    unittest.main()
