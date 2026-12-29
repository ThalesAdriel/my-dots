#!/usr/bin/env python3
"""Darkens the picture of single monitors, for those that do not let their own light be changed.

Says the name of every monitor it can do this to, and reads lines like "HDMI-A-1=70 DP-2=40": how bright each one is, in percent, with
the others as they always are. The pictures go back to normal when its input ends. With --list it leaves after the names.

hyprsunset only knows all the screens at once. This is the color table of the graphics card (wlr-gamma-control), so it also covers the
cursor, games and the lock screen, and does not end up in screenshots. It speaks Wayland by itself to not need a package for it.
"""

import array
import fcntl
import os
import select
import signal
import socket
import struct
import sys

DISPLAY, REGISTRY = 1, 2
MANAGER = "zwlr_gamma_control_manager_v1"


class Darken:
    def __init__(self, path):
        self.socket = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.socket.connect(path)
        self.received = b""
        self.last_id = REGISTRY
        self.manager = None
        self.outputs = {}  # what the compositor calls a monitor -> the id it has here
        self.names = {}  # id of a monitor -> "HDMI-A-1"
        self.controls = {}  # id of a monitor -> id of its control
        self.sizes = {}  # id of a control -> the size of its table
        self.shown = {}  # id of a control -> the percent it shows
        self.wanted = {}
        self.synced = None
        self.send(DISPLAY, 1, struct.pack("=I", REGISTRY))
        # The first round brings the monitors, the second their names and the third what can be done to them.
        for _ in range(3):
            self.roundtrip()

    def new_id(self):
        self.last_id += 1
        return self.last_id

    def send(self, target, opcode, body=b"", fd=None):
        extra = [] if fd is None else [(socket.SOL_SOCKET, socket.SCM_RIGHTS, array.array("i", [fd]))]
        self.socket.sendmsg([struct.pack("=II", target, (len(body) + 8) << 16 | opcode) + body], extra)

    def roundtrip(self):
        waiting = self.new_id()
        self.send(DISPLAY, 0, struct.pack("=I", waiting))
        while self.synced != waiting:
            self.receive()

    def receive(self):
        data = self.socket.recv(65536)
        if not data:
            sys.exit("the compositor is gone")
        self.received += data
        while len(self.received) >= 8:
            target, rest = struct.unpack_from("=II", self.received)
            size = rest >> 16
            if len(self.received) < size:
                break
            body, self.received = self.received[8:size], self.received[size:]
            self.event(target, rest & 0xFFFF, body)
        self.control()

    def event(self, target, opcode, body):
        if target == DISPLAY:
            if opcode == 0:
                sys.exit("the compositor refused: " + text(body[8:]))
        elif target == REGISTRY:
            number = struct.unpack_from("=I", body)[0]
            if opcode == 1:
                self.forget(self.outputs.pop(number, None))
                return
            interface = text(body[4:])
            if interface == "wl_output" and struct.unpack("=I", body[-4:])[0] >= 4:
                self.outputs[number] = self.bind(number, interface, 4)
            elif interface == MANAGER:
                self.manager = self.bind(number, interface, 1)
        elif target in self.outputs.values():
            if opcode == 4:
                self.names[target] = text(body)
        elif target in self.controls.values():
            if opcode == 0:
                self.sizes[target] = struct.unpack("=I", body)[0]
                print(next(self.names[output] for output, control in self.controls.items() if control == target), flush=True)
            else:
                # Another program has this one, or the graphics card has no table for it.
                self.sizes.pop(target, None)
        else:
            self.synced = target

    def bind(self, number, interface, version):
        new = self.new_id()
        name = interface.encode() + b"\0"
        name += b"\0" * (-len(name) % 4)
        self.send(REGISTRY, 0, struct.pack("=II", number, len(interface) + 1) + name + struct.pack("=II", version, new))
        return new

    def control(self):
        """Asks for every monitor there is, once: one that is refused in Hyprland is refused to everyone until the next login."""
        for output in self.names:
            if self.manager is not None and output not in self.controls:
                self.controls[output] = self.new_id()
                self.send(self.manager, 0, struct.pack("=II", self.controls[output], output))

    def forget(self, output):
        self.names.pop(output, None)
        control = self.controls.pop(output, None)
        if control is not None:
            self.sizes.pop(control, None)
            self.send(control, 1)

    def apply(self):
        """Brings every monitor to what is wanted of it. One that was just plugged in gets there a few events later."""
        for output, control in self.controls.items():
            percent = self.wanted.get(self.names[output], 100)
            if control in self.sizes and self.shown.get(control, 100) != percent:
                self.shown[control] = percent
                self.show(control, self.sizes[control], percent)

    def show(self, control, size, percent):
        # Half the light and not half the number, or a monitor at 50% would be much darker than a laptop at 50%.
        top = 65535 * (percent / 100) ** (1 / 2.2)
        ramp = array.array("H", (round(top * step / (size - 1)) for step in range(size)))
        fd = os.memfd_create("darken")
        try:
            os.write(fd, ramp.tobytes() * 3)
            os.lseek(fd, 0, os.SEEK_SET)
            self.send(control, 0, fd=fd)
        finally:
            os.close(fd)

    def follow(self, source):
        pending = b""
        while True:
            ready = select.select([self.socket, source], [], [])[0]
            if self.socket in ready:
                self.receive()
            if source in ready:
                data = os.read(source, 4096)
                if not data:
                    return
                *lines, pending = (pending + data).split(b"\n")
                # Of a slider that is being dragged only the last one matters.
                if lines:
                    self.wanted = levels(lines[-1].decode())
            self.apply()


def text(body):
    size = struct.unpack_from("=I", body)[0]
    return body[4 : 3 + size].decode()


def levels(line):
    return {name: int(percent) for name, _, percent in (word.partition("=") for word in line.split())}


def main():
    listing = sys.argv[1:] == ["--list"]
    path = os.path.join(os.environ.get("XDG_RUNTIME_DIR", ""), os.environ.get("WAYLAND_DISPLAY") or "wayland-0")
    if listing:
        signal.alarm(2)
    # The one of a bar that is just being closed has to be gone first.
    with open(path + ".darken", "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        darken = Darken(path)
        if not listing:
            darken.follow(sys.stdin.fileno())


if __name__ == "__main__":
    try:
        main()
    except OSError as error:
        sys.exit(str(error))
