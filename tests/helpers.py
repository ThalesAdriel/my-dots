import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent


class Sandbox(unittest.TestCase):
    """A throwaway $HOME plus a folder of fake commands placed first in PATH."""

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="my-dots-test-"))
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)
        self.home = self.tmp / "home"
        self.config = self.home / ".config"
        self.bin = self.tmp / "bin"
        self.runtime = self.tmp / "run"
        for path in (self.config, self.bin):
            path.mkdir(parents=True)
        self.runtime.mkdir(mode=0o700)

    def env(self, **extra):
        env = {
            "PATH": f"{self.bin}:/usr/local/bin:/usr/bin:/bin",
            "HOME": str(self.home),
            "XDG_CONFIG_HOME": str(self.config),
            "XDG_RUNTIME_DIR": str(self.runtime),
            "XDG_STATE_HOME": str(self.tmp / "state"),
            "XDG_CACHE_HOME": str(self.tmp / "cache"),
            "LC_ALL": "C.UTF-8",
        }
        env.update(extra)
        return env

    def stub(self, name, body):
        path = self.bin / name
        path.write_text("#!/bin/sh\n" + body)
        path.chmod(0o755)

    def write(self, relative, text):
        path = self.config / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)
        return path

    def run_ok(self, args, **kwargs):
        return self.run_ok_full(args, **kwargs).stdout

    def run_ok_full(self, args, **kwargs):
        kwargs.setdefault("env", self.env())
        result = subprocess.run(args, text=True, capture_output=True, timeout=60, **kwargs)
        self.assertEqual(result.returncode, 0, f"{args}\n{result.stdout}\n{result.stderr}")
        return result
