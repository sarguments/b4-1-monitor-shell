from pathlib import Path
import os
import re
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
GUIDE = (ROOT / "docs/B4-1-verification.md").read_text(encoding="utf-8")
SETUP = (ROOT / "scripts/setup-lab.sh").read_text(encoding="utf-8")
HEADER = """Status: active
Logging: on (low)
Default: deny (incoming), allow (outgoing), deny (routed)
New profiles: skip

To                         Action      From
--                         ------      ----
"""
V4 = "20022/tcp ALLOW IN Anywhere\n15034/tcp ALLOW IN Anywhere\n"
V6 = "20022/tcp (v6) ALLOW IN Anywhere (v6)\n15034/tcp (v6) ALLOW IN Anywhere (v6)\n"


class FirewallPolicy(unittest.TestCase):
    def check_status(self, status, expected=1):
        # 설치 스크립트 전체를 실행하지 않고 표준 입력을 읽는 함수만 분리한다
        function = re.search(r"(?ms)^validate_ufw_status\(\) \{\n.*?^\}$", SETUP)
        self.assertIsNotNone(function)
        command = function.group() + "\nvalidate_ufw_status 20022 15034"
        result = subprocess.run(["/bin/bash", "-c", command], input=status, text=True,
                                capture_output=True, timeout=5, env={"PATH": os.defpath, "LC_ALL": "C"})
        self.assertEqual(result.returncode, expected, result.stderr or status)

    def test_documented_table_and_ipv4_only(self):
        table = GUIDE.split("UFW `sudo ufw status verbose`:", 1)[1].split("```text\n", 1)[1].split("```", 1)[0]
        self.check_status(table, 0)
        self.check_status(HEADER + V4, 0)

    def test_unrelated_rules_do_not_grant_inbound_access(self):
        self.check_status(HEADER + V4 + "22/tcp DENY IN Anywhere\n53/udp ALLOW OUT Anywhere\n"
                          "80/tcp ALLOW FWD Anywhere\n", 0)
        for action in ("DENY IN", "REJECT IN", "LIMIT IN", "ALLOW OUT", "ALLOW FWD", "ALLOW"):
            with self.subTest(action=action):
                self.check_status(HEADER + V4.replace("ALLOW IN", action, 1))

    def test_active_status_defaults_and_table_are_required(self):
        for old, new in (("active", "inactive"), ("deny (incoming)", "allow (incoming)"),
                         ("allow (outgoing)", "deny (outgoing)"), ("deny (routed)", "allow (routed)"),
                         ("Status: active", ""), ("From", "Other"), ("------", "")):
            with self.subTest(old=old):
                self.check_status(HEADER.replace(old, new) + V4)

    def test_extra_inbound_or_conflicting_rules_stop_setup(self):
        for row in ("80/tcp ALLOW IN Anywhere", "22/tcp LIMIT IN Anywhere", "Anywhere ALLOW IN Anywhere",
                    "15034/udp ALLOW IN Anywhere", "20022/tcp ALLOW IN Anywhere",
                    "15034/tcp DENY IN Anywhere", "Anywhere REJECT IN Anywhere",
                    "443/tcp (v6) ALLOW IN Anywhere (v6)", "unrecognized rule"):
            with self.subTest(row=row):
                self.check_status(HEADER + V4 + V6 + row + "\n")

    def test_restricted_or_ambiguous_coverage_is_not_enough(self):
        for row in ("20022/tcp ALLOW IN 192.0.2.8", "20022/tcp on eth0 ALLOW IN Anywhere",
                    "20022/tcp ALLOW IN Anywhere 53/udp", "20022/udp ALLOW IN Anywhere",
                    "20022/tcp (v6) ALLOW IN Anywhere", "20022/tcp ALLOW IN Anywhere (v6)"):
            with self.subTest(row=row):
                self.check_status(HEADER + row + "\n15034/tcp ALLOW IN Anywhere\n")

    def test_address_families_need_separate_complete_pairs(self):
        for rows in (V6, V4 + V6.splitlines()[0], V4.splitlines()[0] + "\n" + V6.splitlines()[1],
                     V4 + V6.replace("Anywhere (v6)", "Anywhere", 1)):
            with self.subTest(rows=rows):
                self.check_status(HEADER + rows + "\n")


class ManualLogPreparation(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.directory = Path(tmp.name)
        self.log = self.directory / "monitor.log"
        self.lock = self.directory / ".monitor.lock"
        section = GUIDE.split("### monitor.sh 로그·잠금 파일\n", 1)[1]
        snippet = section.split("```bash\n", 1)[1].split("```", 1)[0]
        self.assertIn("/var/log/agent-app", snippet)
        # 임시 디렉터리에서만 실행한다. 소유자·그룹 변경은 인자만 확인한다
        self.command = """chown() { [[ $1 == agent-admin:agent-core ]]; }
chgrp() { [[ $1 == agent-core ]]; }
chmod() { [[ $2 == ./* && $2 != *..* ]] && /bin/chmod "$@"; }
""" + snippet.replace("/var/log/agent-app", ".")

    def prepare(self, expected=0):
        result = subprocess.run(["/bin/bash", "-c", self.command], cwd=self.directory, text=True,
                                capture_output=True, timeout=5, env={"PATH": "", "LC_ALL": "C"})
        self.assertEqual(result.returncode, expected, result.stderr)

    def test_create_only_missing_log_and_lock(self):
        self.prepare()
        self.assertEqual(set(self.directory.iterdir()), {self.log, self.lock})
        for file in (self.log, self.lock):
            self.assertEqual(file.read_bytes(), b"")
            self.assertEqual(file.stat().st_mode & 0o777, 0o660)
        self.log.write_bytes(b"original")
        self.lock.unlink()
        self.prepare()
        self.assertEqual(self.log.read_bytes(), b"original")
        self.assertTrue(self.lock.is_file())

    def test_repeating_preserves_contents_and_file_identity(self):
        files = [self.log, self.lock] + [self.directory / f"monitor.log.{n}" for n in range(1, 10)]
        for file in files:
            file.write_bytes(file.name.encode() + b"\x00\n")
        before = [(file.stat().st_ino, file.read_bytes()) for file in files]
        unrelated = self.directory / "monitor.log.old"
        unrelated.touch(mode=0o600)
        self.prepare()
        self.prepare()
        self.assertEqual(before, [(file.stat().st_ino, file.read_bytes()) for file in files])
        self.assertEqual({file.stat().st_mode & 0o777 for file in files}, {0o660})
        self.assertEqual(unrelated.stat().st_mode & 0o777, 0o600)

    def test_links_and_special_files_stop_preparation(self):
        target = self.directory / "other"
        target.write_bytes(b"keep")
        target.chmod(0o600)
        self.log.symlink_to(target)
        self.prepare(1)
        self.assertEqual(target.read_bytes(), b"keep")
        self.assertEqual(target.stat().st_mode & 0o777, 0o600)
        self.log.unlink()
        self.lock.symlink_to(self.directory / "missing")
        self.prepare(1)
        self.assertFalse(self.lock.exists())
        self.lock.unlink()
        os.mkfifo(self.directory / "monitor.log.9")
        self.prepare(1)
        self.assertFalse(self.log.exists())
        self.assertFalse(self.lock.exists())


class LogRotation(unittest.TestCase):
    CONFIG = (ROOT / "config/logrotate.conf").read_text(encoding="utf-8")
    MONITOR = (ROOT / "bin/monitor.sh").read_text(encoding="utf-8")

    def test_config_keeps_ten_files_of_at_most_ten_megabytes(self):
        body = re.search(r"(?ms)^/var/log/agent-app/monitor\.log \{\n(.*?)^\}$", self.CONFIG)
        self.assertIsNotNone(body)
        directives = {line.split()[0]: line.split()[1:] for line in body.group(1).splitlines() if line.strip()}
        self.assertEqual(directives["size"], ["10M"])
        # 현재 파일 1개와 이전 파일 9개
        self.assertEqual(directives["rotate"], ["9"])
        self.assertEqual(directives["create"], ["0660", "agent-admin", "agent-core"])
        self.assertIn("nocompress", directives)

    def test_cron_runs_logrotate_under_the_monitor_lock(self):
        self.assertIn('lock="$log_dir/.monitor.lock"', self.MONITOR)
        self.assertIn('LOCK_FILE="$AGENT_LOG_DIR/.monitor.lock"', SETUP)
        self.assertIn("LOGROTATE_CONF=/etc/agent-app/logrotate.conf", SETUP)
        self.assertIn("* * * * * flock $LOCK_FILE logrotate -s $LOGROTATE_STATE $LOGROTATE_CONF", SETUP)
        self.assertNotIn("/etc/logrotate.d", SETUP.replace("# /etc/logrotate.d", ""))
        # 설정이 cron보다 먼저 설치되어야 첫 실행부터 회전 규칙을 읽는다
        self.assertLess(SETUP.index('install -m 0644 -o root -g root "$LOGROTATE_SOURCE"'),
                        SETUP.index('crontab -u "$ADMIN_USER"'))
