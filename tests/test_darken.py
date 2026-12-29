"""Talks to qsbar/tools/darken.py as the compositor, which has a color table for each monitor."""
import array
import os
import select
import socket
import struct
import subprocess
import threading
import time

from helpers import REPO, Sandbox

MANAGER = "zwlr_gamma_control_manager_v1"


def words(*values):
    body = b""
    for value in values:
        if isinstance(value, str):
            value = value.encode() + b"\0"
            body += struct.pack("=I", len(value)) + value + b"\0" * (-len(value) % 4)
        else:
            body += struct.pack("=I", value)
    return body


class Compositor:
    """Only what the darkener needs of one, and as unforgiving as Hyprland: whoever asks for a monitor that is taken blocks it for good."""

    def __init__(self, path, monitors):
        self.monitors = monitors  # name -> size of its table, 0 where there is none
        self.numbers = {name: number for number, name in enumerate(monitors, 10)}
        self.tables = {}  # what each one shows
        self.taken = {}
        self.blocked = set()
        self.sets = 0
        self.clients = []
        self.lock = threading.RLock()
        self.server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.server.bind(str(path))
        self.server.listen()
        threading.Thread(target=self.accept, daemon=True).start()

    def accept(self):
        while True:
            try:
                client = self.server.accept()[0]
            except OSError:
                return
            threading.Thread(target=Client(self, client).serve, daemon=True).start()

    def unplug(self, name):
        with self.lock:
            number = self.numbers.pop(name)
            self.taken.pop(name, None)
            self.tables.pop(name, None)
            for client in self.clients:
                client.unplugged(name, number)

    def plug(self, name, number):
        with self.lock:
            self.numbers[name] = number
            for client in self.clients:
                client.send(client.registry, 0, words(number, "wl_output", 4))


class Client:
    def __init__(self, compositor, connection):
        self.compositor, self.connection = compositor, connection
        self.registry = None
        self.objects = {1: ("display", None)}

    def send(self, target, opcode, body=b""):
        try:
            self.connection.sendall(struct.pack("=II", target, (len(body) + 8) << 16 | opcode) + body)
        except OSError:
            pass

    def serve(self):
        data, files = b"", []
        with self.compositor.lock:
            self.compositor.clients.append(self)
        while True:
            try:
                more, extra, _, _ = self.connection.recvmsg(65536, socket.CMSG_SPACE(64))
            except OSError:
                more, extra = b"", []
            if not more:
                break
            for _, _, received in extra:
                files += array.array("i", received)
            data += more
            while len(data) >= 8:
                target, rest = struct.unpack_from("=II", data)
                size = rest >> 16
                if len(data) < size:
                    break
                body, data = data[8:size], data[size:]
                with self.compositor.lock:
                    self.request(target, rest & 0xFFFF, body, files)
        with self.compositor.lock:
            self.compositor.clients.remove(self)
            for kind, name in list(self.objects.values()):
                if kind == "control":
                    self.release(name)

    def request(self, target, opcode, body, files):
        kind, name = self.objects[target]
        compositor = self.compositor
        if kind == "display" and opcode == 0:
            self.send(struct.unpack("=I", body)[0], 0, words(0))
        elif kind == "display":
            self.registry = struct.unpack("=I", body)[0]
            self.objects[self.registry] = ("registry", None)
            # Not everything a compositor has is for this.
            for number, interface in ((1, "wl_compositor"), (2, MANAGER)):
                self.send(self.registry, 0, words(number, interface, 1))
            for number in compositor.numbers.values():
                self.send(self.registry, 0, words(number, "wl_output", 4))
        elif kind == "registry":
            number, new = struct.unpack("=I", body[:4])[0], struct.unpack("=I", body[-4:])[0]
            if number == 2:
                self.objects[new] = ("manager", None)
                return
            name = next(name for name, its in compositor.numbers.items() if its == number)
            self.objects[new] = ("output", name)
            self.send(new, 0, words(0, 0, 300, 200, 0, "Maker", "Model", 0))
            self.send(new, 4, words(name))
            self.send(new, 2)
        elif kind == "manager":
            new, output = struct.unpack("=II", body)
            name = self.objects[output][1]
            size = compositor.monitors[name]
            if name in compositor.taken or name in compositor.blocked or size == 0:
                if name in compositor.taken:
                    compositor.blocked.add(name)
                self.objects[new] = ("refused", name)
                self.send(new, 1)
                return
            compositor.taken[name] = new
            self.objects[new] = ("control", name)
            self.send(new, 0, words(size))
        elif kind == "control" and opcode == 0:
            with os.fdopen(files.pop(0), "rb") as file:
                table = array.array("H", file.read())
            size = compositor.monitors[name]
            red, green, blue = (table[n * size : (n + 1) * size].tolist() for n in range(3))
            assert len(table) == size * 3 and red == green == blue, "not a table of this monitor"
            compositor.tables[name] = red
            compositor.sets += 1
        elif kind == "control":
            self.release(name)
            self.objects[target] = ("gone", None)

    def release(self, name):
        self.compositor.taken.pop(name, None)
        self.compositor.tables.pop(name, None)

    def unplugged(self, name, number):
        for target, (kind, its) in list(self.objects.items()):
            if its == name and kind == "control":
                self.objects[target] = ("refused", name)
                self.send(target, 1)
        self.send(self.registry, 1, words(number))


class Darken(Sandbox):
    def compositor(self, **monitors):
        compositor = Compositor(self.runtime / "wayland-7", {name.replace("_", "-"): size for name, size in monitors.items()})
        self.addCleanup(compositor.server.close)
        # Ends the wait for the next client.
        self.addCleanup(compositor.server.shutdown, socket.SHUT_RDWR)
        return compositor

    def command(self, *args):
        return ["python3", str(REPO / "qsbar/tools/darken.py"), *args]

    def names(self):
        return self.run_ok(self.command("--list"), env=self.env(WAYLAND_DISPLAY="wayland-7")).split()

    def start(self):
        darkener = subprocess.Popen(self.command(), stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, env=self.env(WAYLAND_DISPLAY="wayland-7"))
        self.addCleanup(darkener.stdout.close)
        self.addCleanup(self.stop, darkener)
        return darkener

    @staticmethod
    def stop(darkener):
        if not darkener.stdin.closed:
            darkener.stdin.close()
        darkener.wait(5)

    @staticmethod
    def tell(darkener, *lines):
        darkener.stdin.write("".join(line + "\n" for line in lines))
        darkener.stdin.flush()

    def assertShows(self, compositor, **percents):
        """In percent of the light, which for a screen is not the percent of the number."""
        expected = {name.replace("_", "-"): percent for name, percent in percents.items()}
        deadline = time.monotonic() + 5
        while True:
            with compositor.lock:
                shown = {name: round((table[-1] / 65535) ** 2.2 * 100) for name, table in compositor.tables.items()}
            if shown == expected:
                return
            self.assertLess(time.monotonic(), deadline, f"{shown} != {expected}")
            time.sleep(0.02)

    def test_names_what_it_can_darken(self):
        compositor = self.compositor(eDP_1=1024, HDMI_A_1=256, Virtual_1=0)
        self.assertEqual(self.names(), ["eDP-1", "HDMI-A-1"])
        self.assertEqual((compositor.sets, compositor.blocked), (0, set()))

    def test_each_one_on_its_own(self):
        compositor = self.compositor(eDP_1=1024, HDMI_A_1=256)
        darkener = self.start()
        self.tell(darkener, "HDMI-A-1=50")
        self.assertShows(compositor, HDMI_A_1=50)
        table = compositor.tables["HDMI-A-1"]
        self.assertEqual((table[0], table), (0, sorted(table)))
        self.assertAlmostEqual(table[128] / table[255], 128 / 255, places=3)
        self.tell(darkener, "eDP-1=80 HDMI-A-1=10")
        self.assertShows(compositor, eDP_1=80, HDMI_A_1=10)
        # What is not mentioned any more is as it always was.
        self.tell(darkener, "eDP-1=80")
        self.assertShows(compositor, eDP_1=80, HDMI_A_1=100)

    def test_everything_is_normal_without_the_bar(self):
        compositor = self.compositor(HDMI_A_1=256)
        darkener = self.start()
        self.tell(darkener, "HDMI-A-1=50")
        self.assertShows(compositor, HDMI_A_1=50)
        self.stop(darkener)
        self.assertEqual(darkener.returncode, 0)
        self.assertShows(compositor)

    def test_only_the_last_step_of_a_drag(self):
        compositor = self.compositor(HDMI_A_1=256)
        darkener = self.start()
        self.assertEqual(darkener.stdout.readline(), "HDMI-A-1\n")
        self.tell(darkener, *(f"HDMI-A-1={percent}" for percent in range(99, 29, -1)))
        self.assertShows(compositor, HDMI_A_1=30)
        self.tell(darkener, "HDMI-A-1=30")
        self.stop(darkener)
        self.assertEqual(compositor.sets, 1)

    def test_unplugged_and_back(self):
        compositor = self.compositor(eDP_1=1024, HDMI_A_1=256)
        darkener = self.start()
        self.tell(darkener, "HDMI-A-1=50")
        self.assertShows(compositor, HDMI_A_1=50)
        compositor.unplug("HDMI-A-1")
        self.assertShows(compositor)
        compositor.plug("HDMI-A-1", 30)
        self.assertShows(compositor, HDMI_A_1=50)
        # And one it has never seen, as the first time a dock is used.
        compositor.monitors["DP-5"] = 1024
        compositor.plug("DP-5", 31)
        self.assertEqual([self.line(darkener) for _ in range(4)], ["eDP-1", "HDMI-A-1", "HDMI-A-1", "DP-5"])
        self.assertEqual(compositor.blocked, set())

    def line(self, darkener):
        self.assertTrue(select.select([darkener.stdout.buffer.raw], [], [], 5)[0] or darkener.stdout.buffer.peek(1), "it did not say anything")
        return darkener.stdout.readline().strip()

    def test_a_bar_that_restarts(self):
        compositor = self.compositor(HDMI_A_1=256)
        old = self.start()
        self.tell(old, "HDMI-A-1=50")
        self.assertShows(compositor, HDMI_A_1=50)
        new = self.start()
        self.tell(new, "HDMI-A-1=40")
        time.sleep(0.3)
        self.stop(old)
        self.assertShows(compositor, HDMI_A_1=40)
        self.assertEqual(compositor.blocked, set())

    def test_asking_does_not_wait_forever(self):
        compositor = self.compositor(HDMI_A_1=256)
        darkener = self.start()
        self.tell(darkener, "HDMI-A-1=50")
        self.assertShows(compositor, HDMI_A_1=50)
        self.assertNotEqual(subprocess.run(self.command("--list"), env=self.env(WAYLAND_DISPLAY="wayland-7"), timeout=10).returncode, 0)
        self.assertEqual(compositor.blocked, set())

    def test_nobody_there(self):
        result = subprocess.run(self.command("--list"), env=self.env(WAYLAND_DISPLAY="wayland-7"), text=True, capture_output=True)
        self.assertEqual((result.returncode, result.stdout), (1, ""))
        self.assertNotIn("Traceback", result.stderr)
