import os
import pty
import select
import signal
import tempfile
import termios
import time
import unittest
from pathlib import Path

SIME_ZSH = Path(__file__).resolve().parents[1] / "Sime" / "sime.zsh"
ZSH = "/bin/zsh"
KEY_GAP = 0.03
SETTLE = 0.6
DEADLINE = 30
HOLD = "-p dev.sunb.inputmethod.sime.hold"
TYPEAHEAD = "dev.sunb.inputmethod.sime.typeahead"
SHELL_HOLD = "dev.sunb.inputmethod.sime.shellhold"


class SimeZshCase(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name)
        bindir = root / "bin"
        bindir.mkdir()
        self.log = root / "notify.log"
        fake = bindir / "notifyutil"
        fake.write_text('#!/bin/sh\necho "$*" >> "$SIME_LOG"\n')
        fake.chmod(0o755)
        self.output = b""
        self.tty_file = root / "tty"
        (root / ".zshrc").write_text(f"PS1='> '\nprint -r -- $TTY > {self.tty_file}\nsource {SIME_ZSH}\n")
        env = {
            "PATH": f"{bindir}:/usr/bin:/bin",
            "ZDOTDIR": str(root),
            "HOME": str(root),
            "SIME_LOG": str(self.log),
            "TERM": "xterm",
            **self.extra_env(),
        }
        pid, fd = pty.fork()
        if pid == 0:
            os.execve(ZSH, [ZSH, "-i"], env)
        self.pid, self.fd = pid, fd
        self.addCleanup(self.stop)
        self.wait_until(lambda: b"> " in self.output and not self.canonical())
        self.assertFalse(self.canonical())
        self.output = b""

    def extra_env(self):
        return {}

    def stop(self):
        try:
            os.kill(self.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        os.close(self.fd)
        os.waitpid(self.pid, 0)

    def drain(self, seconds):
        end = time.monotonic() + seconds
        while time.monotonic() < end:
            ready, _, _ = select.select([self.fd], [], [], 0.05)
            if ready:
                try:
                    self.output += os.read(self.fd, 65536)
                except OSError:
                    return

    def type(self, keys, settle=SETTLE):
        for key in keys:
            seen = len(self.output)
            os.write(self.fd, key.encode())
            self.wait_until(lambda: len(self.output) > seen)
            self.drain(KEY_GAP)
        self.drain(settle)

    def lines(self):
        return self.log.read_text().splitlines() if self.log.exists() else []

    def wait_until(self, done):
        end = time.monotonic() + DEADLINE
        while not done() and time.monotonic() < end:
            self.drain(0.05)

    def assert_holds(self, count):
        self.wait_until(lambda: len(self.lines()) >= count)
        self.drain(0.2)
        self.assertEqual(self.lines(), [HOLD] * count)

    def canonical(self):
        fd = os.open(self.tty_file.read_text().strip(), os.O_RDONLY | os.O_NOCTTY | os.O_NONBLOCK)
        try:
            return bool(termios.tcgetattr(fd)[3] & termios.ICANON)
        finally:
            os.close(fd)


class SimeZshTest(SimeZshCase):
    def test_letters_outside_quotes_notify(self):
        self.type("rm vkdlf")
        self.assert_holds(7)

    def test_letters_inside_quotes_do_not_notify(self):
        self.type('git commit -m "gks dud')
        self.assert_holds(len("gitcommitm"))
        self.type("\x15echo 'dl")
        self.assert_holds(len("gitcommitm") + len("echo"))

    def test_after_closed_quote_notifies_again(self):
        self.type('echo "a" rm')
        self.assert_holds(len("echo") + len("rm"))

    def test_command_start_sends_shell_pid(self):
        self.type("true\r")
        self.wait_until(lambda: any(TYPEAHEAD in line for line in self.lines()))
        typeahead = [line for line in self.lines() if TYPEAHEAD in line]
        self.assertEqual(typeahead, [f"-s {TYPEAHEAD} {self.pid} -p {TYPEAHEAD}"])

    def test_tty_is_canonical_only_while_a_command_runs(self):
        self.assertFalse(self.canonical())
        self.type("sleep 3\r", settle=0)
        self.wait_until(self.canonical)
        self.assertTrue(self.canonical())
        self.wait_until(lambda: not self.canonical())
        self.assertFalse(self.canonical())


class SimeZshInRexTest(SimeZshCase):
    def extra_env(self):
        return {"REX_BLOCK": "block:test"}

    def test_letters_notify_with_the_shell_but_not_the_letter(self):
        self.type("rm")
        self.wait_until(lambda: len(self.lines()) >= 2)
        self.drain(0.2)
        self.assertEqual(self.lines(), [f"-s {SHELL_HOLD} {self.pid} -p {SHELL_HOLD}"] * 2)

    def test_letters_inside_quotes_do_not_notify(self):
        self.type("'dl")
        self.assertEqual(self.lines(), [])


if __name__ == "__main__":
    unittest.main()
