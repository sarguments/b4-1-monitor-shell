# B4-1 구현 설명과 실습 증거표

아래 표는 **2026-12-15 OrbStack 격리 실습 환경 `b4-lab`(Ubuntu 22.04.5 LTS x86_64, Bash 5.1.16)**에서 실제로 확인한 결과다. `bin/monitor.sh`는 점검과 로그 기록만 하며 SSH·방화벽·계정·cron을 설정하지 않는다. 실습 환경 프로비저닝은 `scripts/setup-lab.sh`가 담당한다. SSH/방화벽을 원격으로 바꾸기 전 기존 세션과 복구 콘솔을 확보하고, 운영 장비가 아닌 전용 실습 환경만 사용한다.

OrbStack 실습 VM 목록:

![OrbStack 실습 VM 목록: b4-lab, b4-lab-fresh](assets/b4-1-orbstack-machines.png)

| 요구 | 확인한 내용 | 상태 |
| --- | --- | --- |
| SSH | `sshd -T`에서 `port 20022`, `permitrootlogin no` 확인. `sshd`가 20022를 IPv4/IPv6로 리슨. 호스트에서 `agent-admin@192.168.139.197 -p 20022` 로그인 성공(uid=1000, 그룹 `agent-admin`·`agent-common`·`agent-core`, 종료 코드 0). 같은 20022 포트로 root SSH 시도는 `Permission denied (publickey,password)`, 종료 코드 255. 호스트에서 TCP 22 연결은 타임아웃 | 실측 완료 |
| 방화벽 | UFW `Status: active`, 기본 정책은 incoming deny·outgoing allow·routed deny. 허용 규칙은 20022/tcp와 15034/tcp뿐이며 IPv4·IPv6 모두 적용 | 실측 완료 |
| 계정·그룹 | `agent-admin` uid=1000(그룹 `agent-admin`·`agent-common`·`agent-core`), `agent-dev` uid=1001(그룹 `agent-dev`·`agent-common`·`agent-core`), `agent-test` uid=1002(그룹 `agent-test`·`agent-common`). `agent-common`에는 세 계정 모두, `agent-core`에는 `agent-admin`·`agent-dev`만 소속 | 실측 완료 |
| 파일·디렉터리 | `/home/agent-admin/agent-app`은 `agent-admin:agent-common` 0750, `upload_files`는 `agent-admin:agent-common` 2770, `api_keys`는 `agent-admin:agent-core` 2770, `bin`은 `agent-dev:agent-core` 0750, `/var/log/agent-app`은 `agent-admin:agent-core` 2770. `/home/agent-admin`에는 ACL `group:agent-common:--x`(통과 전용, mask `r-x`). 세 계정 모두 `upload_files`에 파일 생성 가능, `agent-admin`·`agent-dev`는 `/var/log/agent-app` 쓰기 가능, `agent-test`는 `api_keys`와 `/var/log/agent-app` 접근 시 `Permission denied`. `api_keys` 아래에는 `secret.key`와 `t_secret.key`가 모두 있다. 제공 바이너리가 읽는 `secret.key`는 `agent-admin:agent-core` 0660(내용은 기록하지 않음)이며, `t_secret.key`는 원래 과제 문구에 적힌 이름이다 | 실측 완료 |
| 제공 앱 | `/home/agent-admin/agent-app/bin/agent-app-linux-x86`는 `agent-admin:agent-core` 0750. `agent-admin`으로 `AGENT_HOME=/home/agent-admin/agent-app`, `AGENT_PORT=15034`, `AGENT_UPLOAD_DIR=/home/agent-admin/agent-app/upload_files`, `AGENT_KEY_PATH=/home/agent-admin/agent-app/api_keys`, `AGENT_LOG_DIR=/var/log/agent-app` 설정 후 실행. Boot Sequence `[1/5]`~`[5/5]` 모두 `[OK]`, `All Boot Checks Passed!`, `Agent READY`, `0.0.0.0:15034` 리슨 확인. 실습 종료 시점에도 PID 3840/3845로 실행 중 | 실측 완료 |
| monitor.sh | `agent-dev:agent-core` 0750으로 설치. 비root 실행은 `sudo -n ufw status`를 쓰며, `/etc/sudoers.d/agent-monitor`(root:root 0440)에 `agent-admin ALL=(root) NOPASSWD: /usr/sbin/ufw status` 한 줄만 두고 `visudo -cf` 통과. 해당 명령은 허용되고 별도 `sudo -n /usr/bin/id`는 거부됨. `agent-admin` 수동 실행 시 프로세스 OK(PID 3840), 포트 OK, `firewall: ufw active`, 표본 한 줄 추가, 종료 코드 0. 아래 실패·경고·회전 검증은 통제된 실험으로 별도 확인 | 실측 완료 |
| cron | `agent-admin` crontab에 `SHELL=/bin/bash`, 명시적 `PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin`, `AGENT_HOME`, `AGENT_PORT=15034`, `AGENT_LOG_DIR=/var/log/agent-app`, `MONITOR_PROCESS=agent-app-linux-x86`, `* * * * * /home/agent-admin/agent-app/bin/monitor.sh >> /var/log/agent-app/cron-monitor.out 2>&1` 등록. 로그 줄 수가 2026-12-15 21:14:02 KST에 1→2로 증가. UFW 권한 수정 후 21:24:02 KST 실행에서 프로세스 OK, 포트 OK, `firewall: ufw active`, 표본 한 줄 기록 확인 | 실측 완료 |

키 파일은 내용이나 계정 자격 증명을 증거에 넣지 않는다. fixture 테스트 8건(`python3 -B -m unittest discover -s tests -q`)은 통과했지만 Linux 설정 증거와 구분한다. 각 요구의 설정 파일과 명령 출력은 아래에 그대로 옮겼다.

## 재현 스크립트와 새 VM 검증

실습 환경은 두 스크립트로 다시 만들 수 있다.

- [`scripts/setup-lab.sh`](../scripts/setup-lab.sh): Ubuntu 22.04 게스트에서 root와 Bash로 실행한다. 빠진 패키지(`openssh-server`, `ufw`, `acl`, `cron`, `unzip`, `sudo`, `util-linux`, `procps`, `iproute2`, `coreutils`)를 비대화형으로 설치하고, `agent-common`·`agent-core` 그룹과 `agent-admin`·`agent-dev`·`agent-test` 계정을 정해진 멤버십으로 만든다. 디렉터리 권한과 ACL, `api_keys/secret.key`·`t_secret.key`(값은 기록하지 않음), 제공 ZIP에서 아키텍처에 맞는 x86/arm64 바이너리 추출(`__MACOSX` 제외), `bin/monitor.sh` 설치를 처리한다. 이어 SSHD 설정(20022 포트, root 로그인 거부) 검증·재시작, UFW 기본 정책과 20022/tcp·15034/tcp 허용 및 활성화, `/etc/sudoers.d/agent-monitor` 좁은 sudo 규칙, `agent-admin` crontab 교체와 cron 활성화, 앱 백그라운드 실행·15034 리슨 대기, monitor 점검 1회를 수행한다. 이미 실행 중인 앱은 그대로 두고, UFW 규칙이나 cron 항목을 중복으로 만들지 않는다.
- [`scripts/create-b4-lab.sh`](../scripts/create-b4-lab.sh): macOS+OrbStack 호스트에서 격리된 Ubuntu 22.04 amd64 VM(4G, 2 CPU)을 만들고, 래퍼가 스크립트·바이너리·제공 ZIP을 `/tmp/b41`에 올려 `sudo -n bash /tmp/b41/scripts/setup-lab.sh`를 실행한 뒤 업로드 임시 파일을 정리한다. 인자로 머신 이름을 받고 기본값은 `b4-lab-repro`다. 같은 이름의 VM이 이미 있으면 거부하며 VM을 삭제하지 않는다.

macOS+OrbStack 호스트에서 래퍼로 재현하는 명령:

```bash
./scripts/create-b4-lab.sh b4-lab-repro
```

Ubuntu 22.04 게스트 콘솔에서 직접 실행하는 명령:

```bash
sudo bash scripts/setup-lab.sh
```

**준비물:** 래퍼는 macOS와 OrbStack, 독립 실행은 Ubuntu 22.04와 Bash가 필요하다. 운영 장비가 아닌 전용 VM과 복구 콘솔 접근이 필요하다.

**주의 사항:** SSH가 20022 포트로 재시작되고 root 원격 로그인이 막히며 UFW 설정이 바뀐다. `agent-admin` crontab은 통째로 실습 정의로 교체된다. 기존 UFW 허용 규칙은 삭제하거나 초기화하지 않고 보존하며, 추가 허용 규칙이 있으면 경고만 출력한다. 앱은 `agent-admin` 소유로 백그라운드에서 시작되고 `/var/log/agent-app/agent-app.out`에 로그를 남긴다. 키 기본값은 테스트용이며 `B41_KEY_VALUE`로 덮어쓸 수 있고, 키 값은 화면이나 로그에 출력하지 않는다.

### `b4-lab-fresh` 검증 (2026-12-15)

원래 `b4-lab` 실측과 별도로, 2026-12-15 OrbStack 격리 머신 `b4-lab-fresh`(Ubuntu 22.04.5 LTS x86_64)를 래퍼로 새로 만들어 재현했다. 아래 내용은 `b4-lab-fresh`에서 얻은 결과이며 앞의 `b4-lab` 증거를 대체하지 않는다.

호스트에서 `./scripts/create-b4-lab.sh b4-lab-fresh`를 실행해 종료 코드 0으로 끝났다. 새 머신 생성 후 빠진 패키지 `openssh-server ufw acl unzip`을 설치했고, setup 마지막에 `[OK] B4-1 lab environment is ready`를 출력했다. 계정·홈·앱 바이너리·SSH·UFW·sudoers·cron·monitor 요약도 출력했다.

SSHD와 리슨 포트:

```text
$ sudo sshd -T | grep -E '^(port|permitrootlogin) '
port 20022
permitrootlogin no
$ sudo ss -H -ltnp | grep -E ':(20022|15034) '
LISTEN 0      128    0.0.0.0:20022 0.0.0.0:* users:(("sshd",pid=4685,fd=3))
LISTEN 0      1      0.0.0.0:15034 0.0.0.0:* users:(("agent-app-linux",pid=4057,fd=4))
LISTEN 0      128       [::]:20022    [::]:* users:(("sshd",pid=4685,fd=4))
```

UFW `sudo ufw status verbose`:

```text
Status: active
Logging: on (low)
Default: deny (incoming), allow (outgoing), deny (routed)
New profiles: skip

To                         Action      From
--                         ------      ----
20022/tcp                  ALLOW IN    Anywhere
15034/tcp                  ALLOW IN    Anywhere
20022/tcp (v6)             ALLOW IN    Anywhere (v6)
15034/tcp (v6)             ALLOW IN    Anywhere (v6)
```

계정과 그룹:

```text
uid=1000(agent-admin) gid=1002(agent-admin) groups=1002(agent-admin),1000(agent-common),1001(agent-core)
uid=1001(agent-dev) gid=1003(agent-dev) groups=1003(agent-dev),1000(agent-common),1001(agent-core)
uid=1002(agent-test) gid=1004(agent-test) groups=1004(agent-test),1000(agent-common)
agent-common:x:1000:agent-admin,agent-dev,agent-test
agent-core:x:1001:agent-admin,agent-dev
```

디렉터리·파일 권한과 ACL:

```text
drwxr-x---+ 1 agent-admin agent-admin   72 Dec 15 22:14 /home/agent-admin
drwxr-x---  1 agent-admin agent-common  46 Dec 15 22:14 /home/agent-admin/agent-app
drwxrws---  1 agent-admin agent-core    44 Dec 15 22:14 /home/agent-admin/agent-app/api_keys
drwxr-x---  1 agent-dev   agent-core    58 Dec 15 22:14 /home/agent-admin/agent-app/bin
drwxrws---  1 agent-admin agent-common   0 Dec 15 22:14 /home/agent-admin/agent-app/upload_files
drwxrws---  1 agent-admin agent-core   132 Dec 15 22:14 /var/log/agent-app
$ sudo getfacl -cp /home/agent-admin
user::rwx
group::r-x
group:agent-common:--x
mask::r-x
other::---
```

`api_keys`의 파일은 `secret.key`와 `t_secret.key` 모두 `-rw-rw---- 1 agent-admin agent-core`, 19바이트였다. 내용은 기록하지 않았다. `bin`에는 `agent-app-linux-x86`(6498144바이트, `agent-admin:agent-core`, `-rwxr-x---`)와 `monitor.sh`(8701바이트, `agent-dev:agent-core`, `-rwxr-x---`)가 설치됐다. 실제 출력:

```text
-rwxr-x--- 1 agent-admin agent-core 6498144 ... agent-app-linux-x86
-rwxr-x--- 1 agent-dev agent-core 8701 ... monitor.sh
```

새 VM에서 권한 경계도 다시 확인했다. `agent-test`는 키 읽기 종료 코드 1, 로그 디렉터리 목록 종료 코드 2, `/var/log/agent-app` 쓰기 종료 코드 1이었고 `upload_files` 쓰기는 종료 코드 0이었다. `agent-admin`과 `agent-dev`는 `/var/log/agent-app`에 쓰기 성공(종료 코드 0)이었다.

앱 부팅은 `[1/5]`부터 `[5/5]`까지 모두 `[OK]`였고 `All Boot Checks Passed!`, `Agent READY`가 나왔다. 프로세스는 `4051 /home/agent-admin/agent-app/bin/agent-app-linux-x86`과 `4057 ...`이며 모두 `agent-admin` 소유였다. `0.0.0.0:15034` 리슨은 PID 4057이다.

monitor 로그와 cron:

```text
$ sudo wc -l /var/log/agent-app/monitor.log
3 /var/log/agent-app/monitor.log
[2026-12-15 22:14:53] PID:4051 CPU:3.35% MEM:8.70% DISK_USED:1%
[2026-12-15 22:15:02] PID:4051 CPU:11.42% MEM:8.33% DISK_USED:1%
[2026-12-15 22:15:36] PID:4051 CPU:4.55% MEM:10.10% DISK_USED:1%
```

`cron-monitor.out`:

```text
Checking process 'agent-app-linux-x86'... [OK] (PID: 4051)
Checking port 15034... [OK]
firewall: ufw active
[2026-12-15 22:15:02] PID:4051 CPU:11.42% MEM:8.33% DISK_USED:1%
```

`cron.service`는 `enabled, active`였고, `agent-admin` crontab은 원래 랩 정의와 같은 내용이었다.

호스트에서 SSH 접속을 확인했다. `agent-admin`으로 `192.168.139.192`의 20022 포트 접속은 성공해 `uid=1000(agent-admin) gid=1002(agent-admin) groups=1002(agent-admin),1000(agent-common),1001(agent-core)`를 반환했다. root로 20022 포트 접속은 `Permission denied (publickey,password).`와 종료 코드 255로 거부됐다. 22 포트는 `nc: connectx to 192.168.139.192 port 22 (tcp) failed: Operation timed out`과 종료 코드 1로 연결되지 않았다.

sudoers 파일과 동작:

```text
-r--r----- 1 root root 54 ... /etc/sudoers.d/agent-monitor
agent-admin ALL=(root) NOPASSWD: /usr/sbin/ufw status
```

허용된 `/usr/sbin/ufw status`는 성공했고, 관련 없는 `sudo id`는 거부됐다.

같은 VM에서 `setup-lab.sh`를 다시 실행해 멱등성을 확인했다. `[INFO] Existing agent-app-linux-x86 process kept running`을 출력했고 PID는 실행 전 4051, 실행 후 4051로 같았다. `ufw status numbered` 항목은 20022/tcp, 15034/tcp와 각 IPv6 대응을 합쳐 4개로 유지됐고 중복되지 않았다. crontab은 이전과 같았고 monitor 로그에는 22:15:36 재실행 점검 줄이 추가됐다.

`b4-lab-fresh` VM은 점검용으로 실행 상태를 유지한다. 임시 `b4-lab-repro`는 정리했고 원래 `b4-lab`은 건드리지 않았다. 이 검증은 로컬 실습 VM에서의 재현이며 코디세이 플랫폼 PASS 판정은 아니다.

## 실제 설정과 확인 명령

### SSH

`/etc/ssh/sshd_config.d/10-b4-lab.conf`:

```text
Port 20022
PermitRootLogin no
```

```text
$ sudo sshd -T | grep -E '^(port|permitrootlogin) '
port 20022
permitrootlogin no
$ sudo ss -H -ltnp | grep ':20022 '
LISTEN 0 128 0.0.0.0:20022 0.0.0.0:* users:(("sshd",pid=3079,fd=3))
LISTEN 0 128 [::]:20022 [::]:* users:(("sshd",pid=3079,fd=4))
```

호스트에서 `agent-admin@192.168.139.197 -p 20022` 로그인은 성공했고 `uid=1000`, 그룹 `agent-admin`, `agent-common`, `agent-core`로 확인됐다. `root@192.168.139.197 -p 20022`는 `Permission denied (publickey,password)`, 종료 코드 255로 거부됐다. 호스트에서 TCP 22 연결은 타임아웃됐다.

### UFW

`sudo ufw status verbose`:

```text
Status: active
Logging: on (low)
Default: deny (incoming), allow (outgoing), deny (routed)
New profiles: skip

To                         Action      From
--                         ------      ----
20022/tcp                  ALLOW IN    Anywhere
15034/tcp                  ALLOW IN    Anywhere
20022/tcp (v6)             ALLOW IN    Anywhere (v6)
15034/tcp (v6)             ALLOW IN    Anywhere (v6)
```

### 계정과 그룹

각 계정의 `id`:

```text
uid=1000(agent-admin) gid=1002(agent-admin) groups=1002(agent-admin),1000(agent-common),1001(agent-core)
uid=1001(agent-dev) gid=1003(agent-dev) groups=1003(agent-dev),1000(agent-common),1001(agent-core)
uid=1002(agent-test) gid=1004(agent-test) groups=1004(agent-test),1000(agent-common)
```

`getent group agent-common agent-core`:

```text
agent-common:x:1000:agent-admin,agent-dev,agent-test
agent-core:x:1001:agent-dev,agent-admin
```

### 디렉터리와 권한

`ls -ld`:

```text
drwxr-x---+ 1 agent-admin agent-admin 92 Dec 15 21:17 /home/agent-admin
drwxr-x--- 1 agent-admin agent-common 46 Dec 15 20:55 /home/agent-admin/agent-app
drwxrws--- 1 agent-admin agent-core 44 Dec 15 21:08 /home/agent-admin/agent-app/api_keys
drwxr-x--- 1 agent-dev agent-core 58 Dec 15 21:23 /home/agent-admin/agent-app/bin
drwxrws--- 1 agent-admin agent-common 48 Dec 15 21:00 /home/agent-admin/agent-app/upload_files
drwxrws--- 1 agent-admin agent-core 192 Dec 15 21:18 /var/log/agent-app
```

`sudo getfacl -cp /home/agent-admin`:

```text
user::rwx
group::r-x
group:agent-common:--x
mask::r-x
other::---
```

키 파일 목록(내용은 기록하지 않음): `secret.key`와 `t_secret.key` 모두 `-rw-rw---- 1 agent-admin agent-core`, 19바이트다. 제공 바이너리는 `secret.key`를 읽는다. 원래 과제 문구에 있던 이름은 `t_secret.key`다.

### 제공 앱

환경은 `AGENT_HOME=/home/agent-admin/agent-app`, `AGENT_PORT=15034`, `AGENT_UPLOAD_DIR=/home/agent-admin/agent-app/upload_files`, `AGENT_KEY_PATH=/home/agent-admin/agent-app/api_keys`, `AGENT_LOG_DIR=/var/log/agent-app`로 맞췄다. 실행 출력:

```text
>>> Starting Agent Boot Sequence...
[1/5] Checking User Account               [OK]
   ... Running as service user 'agent-admin' (uid=1000)
[2/5] Verifying Environment Variables     [OK]
[3/5] Checking Required Files             [OK]
[4/5] Checking Port Availability          [OK]
[5/5] Verifying Log Permission            [OK]
All Boot Checks Passed!
Agent READY
```

리슨 확인:

```text
LISTEN 0      1      0.0.0.0:15034 0.0.0.0:* users:(("agent-app-linux",pid=3845,fd=4))
```

### monitor.sh

설치 상태는 `-rwxr-x--- 1 agent-dev agent-core 8701 Dec 15 21:23 /home/agent-admin/agent-app/bin/monitor.sh`였다. `agent-admin`으로 위 환경과 `MONITOR_PROCESS=agent-app-linux-x86`를 주고 직접 실행한 결과:

```text
Checking process 'agent-app-linux-x86'... [OK] (PID: 3840)
Checking port 15034... [OK]
firewall: ufw active
[2026-12-15 21:23:20] PID:3840 CPU:1.31% MEM:3.97% DISK_USED:1%
```

종료 코드는 0이었다. 운영 `monitor.log`의 최근 기록:

```text
[2026-12-15 21:47:02] PID:3840 CPU:0.17% MEM:5.19% DISK_USED:1%
[2026-12-15 21:48:03] PID:3840 CPU:0.17% MEM:5.10% DISK_USED:1%
[2026-12-15 21:49:02] PID:3840 CPU:3.86% MEM:5.23% DISK_USED:1%
[2026-12-15 21:50:02] PID:3840 CPU:2.75% MEM:5.19% DISK_USED:1%
[2026-12-15 21:51:02] PID:3840 CPU:3.05% MEM:5.14% DISK_USED:1%
```

21:51 KST 기준 로그 줄 수는 42줄이었다.

### cron

`sudo crontab -l -u agent-admin`:

```text
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
AGENT_HOME=/home/agent-admin/agent-app
AGENT_PORT=15034
AGENT_LOG_DIR=/var/log/agent-app
MONITOR_PROCESS=agent-app-linux-x86
* * * * * /home/agent-admin/agent-app/bin/monitor.sh >> /var/log/agent-app/cron-monitor.out 2>&1
```

최근 `cron-monitor.out`에는 프로세스 OK, 포트 OK, `firewall: ufw active`와 함께 `[2026-12-15 21:50:02] PID:3840 CPU:2.75% MEM:5.19% DISK_USED:1%` 같은 표본 줄이 찍혔다. 줄 수는 2026-12-15 21:14:02 KST에 1에서 2로 늘었다.

### 통제 실험과 실패·경고 경로

아래 결과는 실패·경고·회전 경로를 보려고 일부러 만든 조건에서 확인했다. 임시 로그 디렉터리와 가짜 `meminfo`/`df`/`ufw` 응답을 사용한 실험은 임시 디렉터리에서 실행하고 정리했다. 운영 로그에는 실제 랩 표본만 남겼다.

- 앱을 일부러 멈춘 상태: `[ERROR] Cannot find process: agent-app-linux-x86`, 종료 코드 1, 새 로그 없음.
- 더미 프로세스만 띄워 프로세스 검사만 통과시키고 포트를 닫아 둔 상태: `[ERROR] Cannot verify TCP LISTEN on port 15034`, 종료 코드 1, 새 로그 없음.
- UFW sudo 규칙을 넣기 전 비root로 실행한 상태: `[WARNING] firewall: ufw=unavailable firewalld=unavailable`, 종료 코드 0. sudo 규칙 적용 후 실제 활성 UFW에서는 `firewall: ufw active`, 종료 코드 0.
- CPU 부하를 일부러 준 상태: `[WARNING] CPU 33.44% > 20%`, 종료 코드 0.
- 합성 `meminfo`를 사용한 상태: `[WARNING] MEM 50.00% > 10%`, 종료 코드 0.
- 가짜 `df`를 사용한 상태: `[WARNING] DISK 81% > 80%`, 종료 코드 0.
- 가짜 `ufw`가 `Status: inactive`를 반환하게 한 상태: `[WARNING] firewall: ufw=inactive`, 종료 코드 0.
- 격리 테스트 로그 디렉터리에서 기본 10 MiB 임계값을 넘긴 상태: `monitor.log`를 `monitor.log.1`로 회전하고 새 `monitor.log`를 만들었다. 종료 코드 0.

## 구술 준비

- **프로세스와 LISTEN을 둘 다 확인하는 이유:** PID가 있어도 서비스 포트가 아직 열리지 않을 수 있다. 반대로 포트 상태만으로는 지정 앱 프로세스가 살아 있는지 알 수 없다.
- **CPU 두 샘플을 쓰는 이유:** `/proc/stat`은 누적 카운터라 한 번의 값만으로는 최근 사용률을 구할 수 없다. 구간별 전체·유휴 증가량으로 계산한다.
- **방화벽 경고를 종료 조건과 분리한 이유:** 앱이 동작하면 장애 분석용 자원 로그가 필요하다. 방화벽 상태를 읽을 수 없는 경우는 활성으로 추정하지 않는다.
- **파일 잠금과 회전을 같이 쓰는 이유:** 겹친 cron 실행이 동시에 같은 로그를 회전하거나 덮지 않도록 회전과 append를 한 잠금으로 묶는다.

## 설정과 장애를 설명할 때

- **SSH와 최소 권한:** SSH를 20022로 옮기면 기본 포트를 향한 무작위 접속 시도가 줄지만 인증이 강해지는 건 아니다. Root 원격 로그인을 막고 일반 계정으로 접속한 뒤 필요한 작업에만 권한을 높인다. 공용 업로드 영역과 키·로그 영역을 분리하면 공용 그룹 구성원도 키와 로그에 접근하지 못한다. 허용과 거부는 실습 계정으로 직접 확인했다.
- **프로세스는 있는데 포트가 안 열릴 때:** 앱 시작 로그에서 오류가 먼저 나왔는지 보고, 앱의 설정 포트와 리슨 주소를 `ss -ltn` 결과와 비교한다. 루프백 주소에만 묶였는지, 같은 포트를 다른 프로세스가 쓰는지, 앱 초기화가 끝났는지를 구분한다. 서버 안에서 리슨이 확인된 뒤 외부 접속만 실패하면 방화벽과 접속 경로를 점검한다. 방화벽은 보통 로컬 리슨 자체가 아니라 외부 연결을 막는다.
- **로그 추가와 보존:** `>`는 대상 파일의 기존 내용을 지우고 쓰지만, `>>`는 마지막에 이어 쓴다. 정상 기록에는 `>>`를 사용한다. 공간이 급하면 우선 별도 보존본을 확보한 뒤 보존 기간이 지난 회전본부터 정리한다. 기록 중인 파일을 직접 삭제하지 않는다. 이후 스크립트의 파일 크기 제한과 회전을 유지하고, `df -h`와 로그 개수·최근 시각을 주기적으로 확인한다.
- **다른 서비스에 적용할 때:** 웹서버라면 실제 실행 파일명(`MONITOR_PROCESS`), 리슨 포트(`AGENT_PORT`), 별도 로그 경로(`AGENT_LOG_DIR`)를 먼저 정한다. 리슨은 응답 성공과 다르므로 HTTP 응답 검사는 별도로 설계한다. CPU·메모리·디스크 임계값은 현재 코드에 고정되어 있어 환경변수만으로 바뀌지 않는다. 서비스에 맞춰 변경한다면 정상 부하를 먼저 관찰하고 경계 조건을 다시 테스트한다. 이 항목은 확장 설계이며 현재 웹서버를 점검했다는 뜻이 아니다.

## 교육장 실행 파일 선택

[코디세이 제공 ZIP](../attachments/agent-app.zip)에는 Python 소스 대신 Linux 실행 파일 두 개가 있다. 교육장 **호스트 macOS가 아니라 실제 Linux 게스트의** `uname -s`, `uname -m`, `cat /etc/os-release`를 먼저 확인한다. `x86_64`면 `agent-app-linux-x86`, `aarch64`/ `arm64`면 `agent-app-linux-arm64`를 쓴다. `__MACOSX` 항목은 실행하지 않는다. 압축을 푼 실행 파일은 저장소 밖의 실습 경로에 둔다.

제공 실행 파일 이름 그대로 쓴다면 `agent-admin`의 수동 점검과 cron 모두에 해당 `MONITOR_PROCESS` 값을 넣는다. 예: x86-64 게스트의 수동 점검은 `MONITOR_PROCESS=agent-app-linux-x86 "$AGENT_HOME/bin/monitor.sh"`. cron에는 실제 절대 스크립트 경로와 계정 환경에 맞는 PATH·로그 경로도 함께 기록한다. `MONITOR_PROCESS`는 보안상 경로가 아니라 파일명만 받는다. `agent_app.py`는 별도 Python 버전이 있는 경우의 기본값이다.

제공 바이너리는 `AGENT_KEY_PATH=/home/agent-admin/agent-app/api_keys`와 그 안의 `secret.key`를 사용한다. 원래 과제 문구는 `AGENT_KEY_PATH`를 `t_secret.key` 파일 경로로 설명했지만, 제공 바이너리는 `api_keys` 디렉터리 경로를 받아 그 안의 `secret.key`를 확인하므로 실습은 바이너리 기준으로 진행했다. 2026-12-15 `b4-lab`(Ubuntu 22.04.5 LTS x86_64, Bash 5.1.16)에서 이 설정으로 직접 실행해 5단계 `[OK]`, `All Boot Checks Passed!`, `Agent READY`, TCP 15034 리슨까지 확인했다. 같은 날 `b4-lab-fresh`에서도 래퍼를 통한 재현으로 같은 부팅 단계와 리슨을 확인했다. 키 내용은 증거에 남기지 않는다.

### 교육장 점검 전 확인할 도구
Bash 5.1.16, procps의 `pgrep`, iproute2의 `ss`, util-linux의 `flock`, `awk`, `df`, UFW가 `b4-lab`에서 동작하는 것을 확인했다. `agent-admin`에게 기존 로그 디렉터리(`/var/log/agent-app`, `agent-admin:agent-core` 2770) 쓰기 권한이 있어야 한다. 비root `monitor.sh`가 UFW 상태를 읽으려면 `/etc/sudoers.d/agent-monitor`에 `agent-admin ALL=(root) NOPASSWD: /usr/sbin/ufw status`만 허용하는 규칙(root:root 0440, `visudo -cf` 통과)이 필요하다. 이 좁은 규칙은 `ufw status` 한 명령만 허용하며, 다른 `sudo` 실행은 비밀번호를 요구하도록 유지한다. 권한이 없어 방화벽 상태를 읽지 못할 때는 활성이라고 가정하지 않고 `firewall: ufw=unavailable` 경고를 남긴다.

잠금과 회전의 관리 범위는 새 로그 디렉터리의 `monitor.log` 및 `.1`~`.9`다. 구형 회전 도구가 만든 로그는 자동 삭제하지 않는다. 프로세스 실행 인자와 TCP LISTEN은 별개의 검사다. 랩에서는 앱 실행 중 TCP 15034 리슨을 확인했지만, `monitor.sh`는 프로세스 존재와 포트 리슨을 각각 확인할 뿐 해당 PID가 그 포트를 열었다는 연결까지 검증하지 않는다.
