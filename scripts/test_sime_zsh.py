"""Sime/sime.zsh를 pty의 대화형 zsh에 source하고 키를 하나씩 보내, 가짜 notifyutil이 받은 인자를 본다.

실행: python3 -I scripts/test_sime_zsh.py
"""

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
HOLD = "-p dev.sunb.inputmethod.sime.hold"
TYPEAHEAD = "dev.sunb.inputmethod.sime.typeahead"
OSC_HOLD = b"\x1b]52;e;sime-hold\x07"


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
        self.drain(1.0)

    def extra_env(self):
        return {}

    def stop(self):
        try:
            os.kill(self.pid, signal.SIGKILL)
            os.waitpid(self.pid, 0)
        except ProcessLookupError:
            pass
        os.close(self.fd)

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
            os.write(self.fd, key.encode())
            self.drain(KEY_GAP)
        self.drain(settle)

    def lines(self):
        return self.log.read_text().splitlines() if self.log.exists() else []

    def holds(self):
        lines = self.lines()
        self.assertTrue(all(line == HOLD for line in lines), lines)
        return len(lines)

    def canonical(self):
        fd = os.open(self.tty_file.read_text().strip(), os.O_RDONLY | os.O_NOCTTY | os.O_NONBLOCK)
        try:
            return bool(termios.tcgetattr(fd)[3] & termios.ICANON)
        finally:
            os.close(fd)


class SimeZshTest(SimeZshCase):
    def test_letters_outside_quotes_notify(self):
        self.type("rm vkdlf")
        self.assertEqual(self.holds(), 7)

    def test_letters_inside_quotes_do_not_notify(self):
        self.type('git commit -m "gks dud')
        self.assertEqual(self.holds(), len("gitcommitm"))
        self.type("\x15echo 'dl")
        self.assertEqual(self.holds(), len("gitcommitm") + len("echo"))

    def test_after_closed_quote_notifies_again(self):
        self.type('echo "a" rm')
        self.assertEqual(self.holds(), len("echo") + len("rm"))

    def test_command_start_sends_shell_pid(self):
        self.type("true\r")
        typeahead = [line for line in self.lines() if TYPEAHEAD in line]
        self.assertEqual(typeahead, [f"-s {TYPEAHEAD} {self.pid} -p {TYPEAHEAD}"])

    def test_no_terminal_hold_outside_rex(self):
        self.type("rm")
        self.assertNotIn(OSC_HOLD, self.output)

    def test_tty_is_canonical_only_while_a_command_runs(self):
        self.assertFalse(self.canonical())
        self.type("sleep 1\r", settle=0.3)
        self.assertTrue(self.canonical())
        self.drain(1.2)
        self.assertFalse(self.canonical())


class SimeZshInRexTest(SimeZshCase):
    def extra_env(self):
        return {"REX_BLOCK": "block:test"}

    def test_letters_outside_quotes_tell_the_terminal(self):
        self.type('rm "dl')
        self.assertEqual(self.output.count(OSC_HOLD), len("rm"))


if __name__ == "__main__":
    unittest.main()
