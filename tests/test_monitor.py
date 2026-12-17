from pathlib import Path
import os
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "bin/monitor.sh"
STUB = """#!/bin/bash
case "${0##*/}" in
pgrep) [ "${NO_PID:-0}" = 0 ] || exit 1; echo 4242;;
ss) [ "${NO_PORT:-0}" = 0 ] || exit 0; echo 'LISTEN 0 128 0.0.0.0:15034 0.0.0.0:*';;
ufw) echo "Status: ${FIREWALL:-active}";;
sudo) [ "${1:-}" = "-n" ] || exit 1; shift; exec "$@";;
df) printf 'Filesystem 1024-blocks Used Available Capacity Mounted on\n/dev/vda 100 81 19 81%% /\n';;
sleep) printf 'cpu 40 0 0 160 0 0 0 0 0 0\n' > "$MONITOR_PROC_ROOT/stat";;
flock) exit 0;;
esac
"""

class Monitor(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.path = Path(tmp.name)
        self.log = self.path / "log"
        self.log.mkdir()
        self.proc = self.path / "proc"
        self.proc.mkdir()
        self.cmdline = self.proc / "4242" / "cmdline"
        self.cmdline.parent.mkdir()
        self.cmdline.write_bytes(b"python3\0/opt/agent/agent_app.py\0")
        (self.proc / "meminfo").write_text("MemTotal: 1000 kB\nMemAvailable: 880 kB\n")
        stub = self.path / "stub"
        stub.write_text(STUB)
        stub.chmod(0o755)
        for name in ("pgrep", "ss", "ufw", "sudo", "df", "sleep", "flock"):
            (self.path / name).symlink_to(stub)

    def run_monitor(self, **extra):
        (self.proc / "stat").write_text("cpu 10 0 0 90 0 0 0 0 0 0\n")
        env = dict(os.environ, PATH=f"{self.path}:{os.defpath}", MONITOR_PROC_ROOT=str(self.proc),
                   AGENT_LOG_DIR=str(self.log), AGENT_PORT="15034", MONITOR_SAMPLE_SECONDS="1",
                   MONITOR_FIREWALL="ufw", LC_ALL="C", **extra)
        return subprocess.run(["/bin/bash", str(SCRIPT)], env=env, cwd=ROOT,
                              capture_output=True, text=True, timeout=5)

    def test_healthy_with_threshold_warnings_appends(self):
        out = self.run_monitor()
        self.assertEqual(out.returncode, 0, out.stderr)
        report = out.stdout + out.stderr
        for resource in ("CPU", "MEM", "DISK"):
            self.assertRegex(report, rf"(?mi)^.*\[WARNING\].*{resource}")
        self.assertRegex((self.log / "monitor.log").read_text(),
                         r"\[\d{4}-\d\d-\d\d \d\d:\d\d:\d\d\] PID:4242 CPU:30(?:\.0+)?% MEM:12(?:\.0+)?% DISK_USED:81%")

    def test_missing_process_is_fatal(self):
        self.assertEqual(self.run_monitor(NO_PID="1").returncode, 1)
        self.assertFalse((self.log / "monitor.log").exists())

    def test_unrelated_process_argument_is_not_agent(self):
        self.cmdline.write_bytes(b"python3\0/tmp/unrelated.py\0--label\0agent_app.py\0")
        self.assertEqual(self.run_monitor().returncode, 1)
        self.assertFalse((self.log / "monitor.log").exists())

    def test_classroom_binary_names_are_accepted(self):
        for name in ("agent-app-linux-x86", "agent-app-linux-arm64"):
            with self.subTest(name=name):
                self.cmdline.write_bytes(f"/opt/agent/{name}\0".encode())
                self.assertEqual(self.run_monitor(MONITOR_PROCESS=name).returncode, 0)

    def test_missing_listen_is_fatal(self):
        self.assertEqual(self.run_monitor(NO_PORT="1").returncode, 1)
        self.assertFalse((self.log / "monitor.log").exists())

    def test_inactive_firewall_only_warns(self):
        out = self.run_monitor(FIREWALL="inactive")
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertRegex(out.stdout + out.stderr, r"(?mi)\[WARNING\].*firewall")
        self.assertTrue((self.log / "monitor.log").is_file())

    def test_active_firewall_is_reported(self):
        out = self.run_monitor(FIREWALL="active")
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertIn("firewall: ufw active", out.stdout)

    def test_monitor_only_appends_and_leaves_rotation_to_logrotate(self):
        for i in range(1, 10):
            (self.log / f"monitor.log.{i}").write_text(f"old {i}\n")
        (self.log / "monitor.log").write_text("x" * 120 + "\n")
        self.assertEqual(self.run_monitor().returncode, 0)
        lines = (self.log / "monitor.log").read_text().splitlines()
        self.assertEqual(lines[0], "x" * 120)
        self.assertRegex(lines[1], r"^\[\d{4}-\d\d-\d\d \d\d:\d\d:\d\d\] PID:4242 ")
        self.assertEqual(len(lines), 2)
        for i in range(1, 10):
            self.assertEqual((self.log / f"monitor.log.{i}").read_text(), f"old {i}\n")
        self.assertFalse((self.log / "monitor.log.10").exists())

    def test_new_log_and_lock_are_group_writable(self):
        self.assertEqual(self.run_monitor().returncode, 0)
        for name in ("monitor.log", ".monitor.lock"):
            with self.subTest(name=name):
                self.assertEqual((self.log / name).stat().st_mode & 0o777, 0o660)
