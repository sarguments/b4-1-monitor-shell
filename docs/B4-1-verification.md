# B4-1 구현 설명과 실습 증거표

아래 표는 **2026-12-15 OrbStack 격리 실습 환경 `b4-lab`(Ubuntu 22.04.5 LTS x86_64, Bash 5.1.16)**에서 실제로 확인한 결과다. `bin/monitor.sh`는 점검과 로그 기록만 하며 SSH·방화벽·계정·cron을 설정하지 않는다. 실습 환경 프로비저닝은 `scripts/setup-lab.sh`가 담당한다. SSH/방화벽을 원격으로 바꾸기 전 기존 세션과 복구 콘솔을 확보하고, 운영 장비가 아닌 전용 실습 환경만 사용한다.

OrbStack 실습 VM 목록:

![OrbStack 실습 VM 목록: b4-lab, b4-lab-fresh](assets/b4-1-orbstack-machines.png)

| 요구 | 확인한 내용 | 상태 |
| --- | --- | --- |
| SSH | `sshd -T`에서 `port 20022`, `permitrootlogin no` 확인. `sshd`가 20022를 IPv4/IPv6로 리슨. 호스트에서 `agent-admin@192.168.139.197 -p 20022` 로그인 성공(uid=1000, 그룹 `agent-admin`·`agent-common`·`agent-core`, 종료 코드 0). 같은 20022 포트로 root SSH 시도는 `Permission denied (publickey,password)`, 종료 코드 255. 호스트에서 TCP 22 연결은 타임아웃 | 실측 완료 |
| 방화벽 | UFW `Status: active`, 기본 정책은 incoming deny·outgoing allow·routed deny. 허용 규칙은 20022/tcp와 15034/tcp뿐이며 IPv4·IPv6 모두 적용 | 실측 완료 |
| 계정·그룹 | `agent-admin` uid=1000(그룹 `agent-admin`·`agent-common`·`agent-core`), `agent-dev` uid=1001(그룹 `agent-dev`·`agent-common`·`agent-core`), `agent-test` uid=1002(그룹 `agent-test`·`agent-common`). `agent-common`에는 세 계정 모두, `agent-core`에는 `agent-admin`·`agent-dev`만 소속 | 실측 완료 |
| 파일·디렉터리 | `/home/agent-admin/agent-app`은 `agent-admin:agent-common` 0750, `upload_files`는 `agent-admin:agent-common` 2770, `api_keys`는 `agent-admin:agent-core` 2770, `bin`은 `agent-dev:agent-core` 0750, `/var/log/agent-app`은 `agent-admin:agent-core` 2770. `/home/agent-admin`에는 ACL `group:agent-common:--x`(통과 전용, mask `r-x`). 세 계정 모두 `upload_files`에 파일 생성 가능, `agent-admin`·`agent-dev`는 `/var/log/agent-app` 쓰기 가능, `agent-test`는 `api_keys`와 `/var/log/agent-app` 접근 시 `Permission denied`. `api_keys` 아래에는 `secret.key`와 `t_secret.key`가 모두 있다. 제공 바이너리가 읽는 `secret.key`는 `agent-admin:agent-core` 0660(내용은 기록하지 않음)이며, `t_secret.key`는 원래 과제 문구에 적힌 이름이다. `monitor.log`·`.monitor.lock`은 `agent-core` 그룹 쓰기가 가능한 0660이며, `agent-admin`·`agent-dev` 모두 `monitor.sh`로 기록할 수 있다(아래 [로그 파일 권한](#로그-파일-권한) 참고) | 실측 완료 |
| 제공 앱 | `/home/agent-admin/agent-app/bin/agent-app-linux-x86`는 `agent-admin:agent-core` 0750. `agent-admin`으로 `AGENT_HOME=/home/agent-admin/agent-app`, `AGENT_PORT=15034`, `AGENT_UPLOAD_DIR=/home/agent-admin/agent-app/upload_files`, `AGENT_KEY_PATH=/home/agent-admin/agent-app/api_keys`, `AGENT_LOG_DIR=/var/log/agent-app` 설정 후 실행. Boot Sequence `[1/5]`~`[5/5]` 모두 `[OK]`, `All Boot Checks Passed!`, `Agent READY`, `0.0.0.0:15034` 리슨 확인. 실습 종료 시점에도 PID 3840/3845로 실행 중 | 실측 완료 |
| monitor.sh | `agent-dev:agent-core` 0750으로 설치. 비root 실행은 `sudo -n ufw status`를 쓰며, `/etc/sudoers.d/agent-monitor`(root:root 0440)에 `%agent-core ALL=(root) NOPASSWD: /usr/sbin/ufw status` 한 줄만 두고 `visudo -cf` 통과. `agent-admin`·`agent-dev`는 해당 명령만 허용되고 `sudo -n /usr/bin/id`는 거부되며, `agent-test`는 둘 다 거부됨. `agent-admin`과 `agent-dev` 수동 실행 모두 프로세스 OK, 포트 OK, `firewall: ufw active`, 표본 한 줄 추가, 종료 코드 0. `agent-test`는 실행 자체가 `Permission denied`(종료 코드 126). 아래 실패·경고 검증은 통제된 실험으로 별도 확인 | 실측 완료 |
| cron | `agent-admin` crontab에 `SHELL=/bin/bash`, 명시적 `PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin`, `AGENT_HOME`, `AGENT_PORT=15034`, `AGENT_LOG_DIR=/var/log/agent-app`, `MONITOR_PROCESS=agent-app-linux-x86`, `* * * * * /home/agent-admin/agent-app/bin/monitor.sh >> /var/log/agent-app/cron-monitor.out 2>&1` 등록. 로그 줄 수가 2026-12-15 21:14:02 KST에 1→2로 증가. 22:36:02 KST 자동 실행에서도 프로세스 OK, 포트 OK, `firewall: ufw active`, 표본 한 줄 기록 확인 | 실측 완료 |
| 로그 회전 | 2026-12-17 `b4-lab-849779a`. `/etc/agent-app/logrotate.conf`(root:root 0644)에 `size 10M`, `rotate 9`, `create 0660 agent-admin agent-core`. `agent-admin` crontab의 `flock /var/log/agent-app/.monitor.lock logrotate ...`가 16:15:01 KST에 자동 실행되어 syslog에 `CMD`가 남고 상태 파일이 생김. 실제 설정 사본으로 10,485,760바이트에서 회전, 12번 더 회전해도 `monitor.log`와 `.1`~`.9`의 10개 유지, 모두 0660 `agent-admin:agent-core`. 자세한 내용은 [logrotate 전환 검증](#logrotate-전환-검증-2026-12-17) | 실측 완료 |

키 파일은 내용이나 계정 자격 증명을 증거에 넣지 않는다. 2026-12-15에는 맥에서 관제 테스트 9건도 통과했다. 설정에 쓴 명령은 [설정 명령 기록](#설정-명령-기록)에, 각 요구의 설정 파일과 확인 명령 출력은 [실제 설정과 확인 명령](#실제-설정과-확인-명령)에 옮겼다. 일부만 옮긴 출력은 해당 위치에 따로 표시했다.

이후 추가한 [구성 테스트](../tests/test_setup.py)는 UFW 영문 출력 예시와 임시 로그 디렉터리를 사용한다. `python3 -B -m unittest discover -s tests -q`로 관제 테스트와 함께 실행한다. 변경한 구성 절차는 2026-12-16 새 VM `b4-lab-849779a`에서 Ubuntu로 다시 확인했다([아래 절](#b4-lab-849779a-재검증-2026-12-16)). 사용자 본인의 직접 재현은 남아 있다.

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

**주의 사항:** SSH가 20022 포트로 재시작되고 root 원격 로그인이 막히며 UFW 설정이 바뀐다. 구성 도구는 기존 UFW 규칙을 삭제하거나 초기화하지 않는다. [방화벽 확인](#방화벽ufw)에 실패하면 준비 완료를 표시하지 않고 중단한다. 이미 적용한 설정은 자동으로 되돌리지 않는다. 확인을 통과한 뒤에는 `agent-admin` crontab을 통째로 실습 정의로 교체한다. 앱은 `agent-admin` 소유로 백그라운드에서 시작되고 `/var/log/agent-app/agent-app.out`에 로그를 남긴다. 키 기본값은 테스트용이며 `B41_KEY_VALUE`로 덮어쓸 수 있고, 키 값은 화면이나 로그에 출력하지 않는다.

### `b4-lab-fresh` 검증 (2026-12-15)

2026-12-15 OrbStack 격리 머신 `b4-lab-fresh`(Ubuntu 22.04.5 LTS x86_64)를 래퍼로 새로 만들어 같은 항목을 재현했다.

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

`api_keys`의 파일은 `secret.key`와 `t_secret.key` 모두 `-rw-rw---- 1 agent-admin agent-core`, 19바이트였다. 내용은 기록하지 않았다. `bin`에는 `agent-app-linux-x86`(6498144바이트, `agent-admin:agent-core`, `-rwxr-x---`)와 `monitor.sh`(8851바이트, `agent-dev:agent-core`, `-rwxr-x---`)가 설치됐다. 실제 출력:

```text
-rwxr-x--- 1 agent-admin agent-core 6498144 ... agent-app-linux-x86
-rwxr-x--- 1 agent-dev agent-core 8851 ... monitor.sh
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
%agent-core ALL=(root) NOPASSWD: /usr/sbin/ufw status
```

`agent-admin`·`agent-dev`는 허용된 `/usr/sbin/ufw status`만 성공했고 관련 없는 `sudo id`는 거부됐다. `agent-test`는 `ufw status`도 거부됐다.

같은 VM에서 `setup-lab.sh`를 다시 실행해 멱등성을 확인했다. `[INFO] Existing agent-app-linux-x86 process kept running`을 출력했고 PID는 실행 전 4051, 실행 후 4051로 같았다. `ufw status numbered` 항목은 20022/tcp, 15034/tcp와 각 IPv6 대응을 합쳐 4개로 유지됐고 중복되지 않았다. crontab은 이전과 같았고 monitor 로그에는 22:15:36 재실행 점검 줄이 추가됐다.

`b4-lab-fresh` VM은 점검용으로 실행 상태를 유지한다.

### `b4-lab-849779a` 재검증 (2026-12-16)

커밋 `849779a`에서 바꾼 UFW 판정과 로그 준비 절차가 실제 Ubuntu에서 동작하는지 새 VM으로 다시 확인했다. 깨끗한 작업 트리(HEAD `849779a`)에서 `./scripts/create-b4-lab.sh b4-lab-849779a`를 실행했고, 15:16:07~15:16:45 KST에 종료 코드 0으로 끝났다. 머신은 Ubuntu 22.04.5 LTS x86_64, Bash 5.1.16이다.

**1. 새 VM 구성.** setup 마지막에 `[OK] B4-1 lab environment is ready`와 `ufw: active, allowed 20022/tcp and 15034/tcp`가 나왔다. 새 판정 함수가 실제 `LC_ALL=C ufw status verbose` 출력(IPv6 줄 포함)을 통과했다는 뜻이다.

```text
$ sshd -T | grep -E "^(port|permitrootlogin) "
port 20022
permitrootlogin no
$ LC_ALL=C ufw status verbose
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

계정·그룹, `/etc/sudoers.d/agent-monitor`, `agent-admin` crontab은 `b4-lab-fresh`와 같았다. 권한 경계도 다시 확인했다. `agent-test`의 키 읽기는 종료 코드 1, 로그 디렉터리 목록은 2, 로그 쓰기는 1이었고 `upload_files` 쓰기는 0이었다. `agent-test`의 `sudo -n ufw status`는 `a password is required`, `agent-dev`의 `sudo -n id`는 종료 코드 1로 거부됐다.

**2. 같은 VM에서 재실행.** cron 기록이 쌓인 뒤 `setup-lab.sh`를 다시 실행했다(종료 코드 0, `[INFO] Existing agent-app-linux-x86 process kept running`).

| 항목 | 재실행 전 | 재실행 후 |
| --- | --- | --- |
| `monitor.log` 파일 번호(inode)·권한 | 21327, `660 agent-admin:agent-core` | 21327, `660 agent-admin:agent-core` |
| `monitor.log` 줄 수 | 3 | 4 (기존 3줄 유지, 재실행 점검 1줄 추가) |
| `.monitor.lock` 파일 번호 | 21328 | 21328 |
| `ufw status numbered`의 ALLOW 수 | 4 | 4 |
| crontab 해시 | `7507a5b2abdd7127` | `7507a5b2abdd7127` |
| 앱 PID | 4067·4073 | 4067·4073 |

**3. 범위 밖 수신 허용이 있으면 중단.** `ufw allow 8080/tcp`를 추가하고 다시 실행하자 아래 오류와 종료 코드 1로 멈췄고, `[OK]`는 나오지 않았다. 8080 규칙(IPv4·IPv6)은 지워지지 않고 그대로 있었다. 규칙을 지운 뒤 다시 실행하면 종료 코드 0으로 통과했고 ALLOW는 다시 4개였다.

```text
[ERROR] UFW 활성 상태·기본 정책·수신 허용 범위를 확인하지 못했습니다. 기존 규칙은 삭제하지 않았습니다. ufw status verbose 결과를 확인하세요
```

**4. 문서의 수동 로그 준비 절차.** [monitor.sh 로그·잠금 파일](#monitorsh-로그잠금-파일)의 Bash 블록을 그대로 꺼내 root로 실행했다. 먼저 회전본 `monitor.log.1`(내용 1줄, `640 agent-admin:agent-admin`)을 만들어 두었다.

| 파일 | 실행 전 | 실행 후 |
| --- | --- | --- |
| `monitor.log` | inode 21327, `660 agent-core`, 해시 `2af943930d3f` | 같음 |
| `monitor.log.1` | inode 21351, `640 agent-admin`, 해시 `8c859a864d41` | inode·해시 같음, `660 agent-core`로 맞춤 |
| `.monitor.lock` | inode 21328, `660 agent-core` | 같음 |

종료 코드는 0이었고 없던 `monitor.log.2`~`.9`는 만들지 않았다. `monitor.log.3`을 `/etc/passwd`로 향하는 심볼릭 링크로 두면 `로그 경로 확인 필요: /var/log/agent-app/monitor.log.3`과 종료 코드 1로 멈췄고 `/etc/passwd`는 `644 root:root` 그대로였다. `monitor.log.4`를 FIFO로 두어도 같은 메시지와 종료 코드 1이었다. 이어 `agent-dev`가 직접 실행한 `monitor.sh`(종료 코드 0)도 같은 `monitor.log`(inode 21327)에 이어 기록했다.

**5. cron과 접속.** `agent-admin` cron이 15:17:02부터 15:21:02까지 매분 기록했고 syslog에도 매분 `CRON[...]: (agent-admin) CMD (...monitor.sh ...)`가 남았다. 같은 OrbStack의 다른 격리 머신에서 접속을 시험했다. `ssh -p 20022 root@192.168.139.17`은 `Permission denied (publickey,password).`와 종료 코드 255로 거부됐고, 22 포트는 연결되지 않았으며(`nc -z` 종료 코드 1), 20022와 15034 포트는 연결됐다(종료 코드 0). 일반 계정 SSH 로그인은 이번에 시험하지 않았다.

`b4-lab-849779a` VM은 점검용으로 실행 상태를 유지한다.

### logrotate 전환 검증 (2026-12-17)

로그 회전을 `monitor.sh` 안의 코드에서 logrotate로 옮긴 뒤, 같은 `b4-lab-849779a`에 바뀐 `setup-lab.sh`, `monitor.sh`, `config/logrotate.conf`를 올려 setup을 다시 실행했다. 올린 세 파일의 SHA-256이 맥의 파일과 같았고, setup은 종료 코드 0으로 끝났다.

```text
[OK] B4-1 lab environment is ready
  - cron: agent-admin, every minute (monitor.sh, logrotate)
  - logrotate: /etc/agent-app/logrotate.conf, size 10M, rotate 9
  - monitor: exit 0, firewall: ufw active
```

**1. 설치 상태.** `/etc/agent-app`은 `root:root 755`, `/etc/agent-app/logrotate.conf`는 `root:root 644`다. `agent-admin`은 설정을 읽어 실행만 하고 고칠 수 없다. `/etc/logrotate.d`에는 agent 관련 파일을 두지 않았다.

**2. 10 MiB 경계.** 실제 설정에서 경로만 임시 폴더(`agent-admin:agent-core` 2770)로 바꾼 사본을 만들고, `agent-admin` 계정으로 cron과 같은 `flock` 명령을 실행했다.

```text
10485760 바이트 후: 2개 파일
10485761 바이트 후: 2개 파일, .1 크기 10485760, 새 파일 1 660 agent-admin:agent-core
12번 더 회전 후: monitor.log monitor.log.1 monitor.log.2 monitor.log.3 monitor.log.4 monitor.log.5 monitor.log.6 monitor.log.7 monitor.log.8 monitor.log.9
     10 660 agent-admin:agent-core
```

정확히 10,485,760바이트가 되자 회전했고, 새 파일에 1바이트를 더한 두 번째 실행에서는 회전하지 않았다. 그 뒤 12번을 더 회전시켜도 파일은 10개로 유지됐다. 확인 후 임시 폴더는 지웠다.

**3. 실제 경로와 cron.** 16:14:33 KST에 `/var/log/agent-app/monitor.log`(15,624바이트)를 `logrotate -f`로 한 번 강제 회전했다. 종료 코드 0이었다. 기존 `monitor.log`는 `monitor.log.1`로, 기존 `.1`은 `.2`로 밀렸고, 새 `monitor.log`는 0660 `agent-admin:agent-core`로 만들어졌다. 다음 분에는 cron이 두 명령을 모두 실행했다.

```text
Dec 17 16:15:01 b4-lab-849779a CRON[3939]: (agent-admin) CMD (flock /var/log/agent-app/.monitor.lock logrotate -s /var/log/agent-app/.logrotate.state /etc/agent-app/logrotate.conf >> /var/log/agent-app/cron-monitor.out 2
Dec 17 16:15:01 b4-lab-849779a CRON[3940]: (agent-admin) CMD (/home/agent-admin/agent-app/bin/monitor.sh >> /var/log/agent-app/cron-monitor.out 2>&1)
```

16:15:01에 상태 파일 `.logrotate.state`가 생겼고, 16:15:02에 새 `monitor.log`에 `[2026-12-17 16:15:02] PID:3768 CPU:4.64% MEM:6.17% DISK_USED:2%`가 기록됐다. `cron-monitor.out`에 logrotate 오류는 없었다. 이어 `agent-dev`로 직접 실행한 `monitor.sh`도 종료 코드 0으로 같은 파일에 기록했다.

**4. 함께 고친 점.** 처음 실행에서 `[ERROR] ZIP에 agent-app-linux-x86 항목이 없습니다`가 나왔다. ZIP의 SHA-256은 맥과 같았고 항목도 들어 있었다. `unzip -Z1 ... | grep -Fxq`에서 `grep -q`가 찾자마자 끝나면 `unzip`이 출력 도중 끊기고, `pipefail`이 이를 실패로 판정할 수 있다. 같은 명령만 따로 6번 돌렸을 때는 모두 성공했다. 항상이 아니라 가끔 생기는 문제다. `grep`이 끝까지 읽도록 `-q` 대신 `>/dev/null`로 바꾼 뒤 setup이 통과했다.

## 설정 명령 기록

아래는 [`scripts/setup-lab.sh`](../scripts/setup-lab.sh)가 root로 실행하는 설정 명령을 실제 값으로 풀어 옮긴 것이다. 스크립트는 같은 명령에 이미 있는지 확인하는 조건과 결과 검증을 덧붙여 반복 실행해도 중복이 생기지 않게 한다. `b4-lab-fresh`는 이 스크립트로 구성했다. x86-64 게스트 기준이며 ARM64에서는 실행 파일 이름만 `agent-app-linux-arm64`로 바뀐다.

### SSH 포트와 root 원격 로그인

```bash
printf 'Port 20022\nPermitRootLogin no\n' > /etc/ssh/sshd_config.d/10-b4-lab.conf
chmod 0644 /etc/ssh/sshd_config.d/10-b4-lab.conf
sshd -t                      # 설정 문법 검사
systemctl enable ssh.service
systemctl restart ssh.service
```

### 방화벽(UFW)

```bash
ufw default deny incoming
ufw default allow outgoing
ufw default deny routed
ufw allow 20022/tcp
ufw allow 15034/tcp
ufw --force enable
LC_ALL=C ufw status verbose
```

구성 도구는 `Status: active`와 기본 정책(수신 차단·발신 허용·전달 차단)을 먼저 확인한다. 이어 IPv4에서 20022/tcp와 15034/tcp가 각각 한 번씩 `ALLOW IN`으로 모든 출발지(`Anywhere`)에 열렸는지 본다. 표에 IPv6가 보이면 IPv6에서도 두 포트가 같은 조건을 만족해야 한다.

`OUT`(발신)과 `FWD`(전달)는 수신 허용에 포함하지 않는다. 다른 수신 허용이나 접속 횟수를 제한하며 허용하는 `LIMIT IN`, 필수 포트와 충돌하는 차단 규칙이 있으면 구성을 중단한다. 출발지나 인터페이스가 한정된 규칙처럼 이 실습의 단순한 표 형식으로 판정하기 어려워도 중단하고 사람이 실제 출력을 확인한다. 이는 관제 중 방화벽 비활성을 경고만 하는 `monitor.sh`와 다르다.

### 계정·그룹 생성

```bash
groupadd agent-common
groupadd agent-core
for u in agent-admin agent-dev agent-test; do
    groupadd "$u"
    useradd --create-home --gid "$u" --shell /bin/bash "$u"
done
usermod -aG agent-common,agent-core agent-admin
usermod -aG agent-common,agent-core agent-dev
usermod -aG agent-common agent-test
```

계정 비밀번호는 설정하지 않았다.

### 디렉터리·권한·ACL

```bash
chown agent-admin:agent-admin /home/agent-admin
chmod 0750 /home/agent-admin
setfacl -m g:agent-common:--x,m::r-x /home/agent-admin   # agent-common은 통과만 가능

mkdir -p /home/agent-admin/agent-app/{upload_files,api_keys,bin} /var/log/agent-app
chown agent-admin:agent-common /home/agent-admin/agent-app
chmod 0750 /home/agent-admin/agent-app
chown agent-admin:agent-common /home/agent-admin/agent-app/upload_files
chmod 2770 /home/agent-admin/agent-app/upload_files
chown agent-admin:agent-core /home/agent-admin/agent-app/api_keys
chmod 2770 /home/agent-admin/agent-app/api_keys
chown agent-dev:agent-core /home/agent-admin/agent-app/bin
chmod 0750 /home/agent-admin/agent-app/bin
chown agent-admin:agent-core /var/log/agent-app
chmod 2770 /var/log/agent-app
```

`2770`의 앞자리 2(setgid)는 디렉터리 안에서 새로 만든 파일이 디렉터리 그룹을 물려받게 한다.

### 키 파일과 실행 파일 설치

```bash
# 키 값은 원문이 지정한 한 줄이며 이 문서에는 적지 않는다
printf '%s\n' "$KEY_VALUE" > /home/agent-admin/agent-app/api_keys/secret.key
printf '%s\n' "$KEY_VALUE" > /home/agent-admin/agent-app/api_keys/t_secret.key
chown agent-admin:agent-core /home/agent-admin/agent-app/api_keys/{secret.key,t_secret.key}
chmod 0660 /home/agent-admin/agent-app/api_keys/{secret.key,t_secret.key}

unzip -p attachments/agent-app.zip agent-app-linux-x86 > /home/agent-admin/agent-app/bin/agent-app-linux-x86
chown agent-admin:agent-core /home/agent-admin/agent-app/bin/agent-app-linux-x86
chmod 0750 /home/agent-admin/agent-app/bin/agent-app-linux-x86

cp bin/monitor.sh /home/agent-admin/agent-app/bin/monitor.sh
chown agent-dev:agent-core /home/agent-admin/agent-app/bin/monitor.sh
chmod 0750 /home/agent-admin/agent-app/bin/monitor.sh
```

### monitor.sh의 방화벽 상태 확인용 sudo 규칙

```bash
printf '%%agent-core ALL=(root) NOPASSWD: /usr/sbin/ufw status\n' > /etc/sudoers.d/agent-monitor
chmod 0440 /etc/sudoers.d/agent-monitor
visudo -cf /etc/sudoers.d/agent-monitor
```

`%agent-core`는 그룹 전체를 뜻한다. `monitor.sh`를 실행할 수 있는 `agent-admin`·`agent-dev`에게 `ufw status` 한 명령만 허용한다.

### monitor.sh 로그·잠금 파일

아래는 기존 기록을 보존하며 권한을 맞추는 Bash 절차다. 앱 설치와 마찬가지로 전용 실습 VM에서만 사용하며, 다른 작업이 로그를 기록하거나 회전하지 않는 시점에 실행한다. 오류가 나면 이후 단계를 진행하지 않는다.

```bash
(
    set -eC
    umask 007
    dir=/var/log/agent-app
    [[ -d $dir && ! -L $dir ]] || exit 1
    files=("$dir/monitor.log" "$dir/.monitor.lock" "$dir"/monitor.log.{1..9})
    # 연결 대상이 사라진 링크도 포함해 모든 경로를 먼저 확인한다
    for f in "${files[@]}"; do
        if [[ -L $f || ( -e $f && ! -f $f ) ]]; then
            printf '로그 경로 확인 필요: %s\n' "$f" >&2
            exit 1
        fi
    done
    for f in "$dir/monitor.log" "$dir/.monitor.lock"; do
        if [[ ! -e $f ]]; then
            : > "$f"
            chown agent-admin:agent-core "$f"
        fi
    done
    for f in "${files[@]}"; do
        [[ -f $f && ! -L $f ]] || continue
        chgrp agent-core "$f"
        chmod 0660 "$f"
    done
)
```

`set -eC`는 명령 실패 시 괄호 안의 작업을 중단하고, `>`로 이미 있는 일반 파일을 덮어쓰지 못하게 한다. `monitor.log`와 `.monitor.lock`만 없을 때 만들며 회전본 `.1`~`.9`는 새로 만들지 않는다. 기존 파일은 내용과 파일 번호(inode)를 유지하므로 잠금 대상도 바뀌지 않는다.

### 환경 변수와 앱 실행

앱은 `agent-admin`으로 실행하며 환경 변수는 실행할 때 넘긴다. 계정 프로필(`.bashrc` 등)에는 저장하지 않았다.

```bash
sudo -u agent-admin -H env \
    AGENT_HOME=/home/agent-admin/agent-app \
    AGENT_PORT=15034 \
    AGENT_UPLOAD_DIR=/home/agent-admin/agent-app/upload_files \
    AGENT_KEY_PATH=/home/agent-admin/agent-app/api_keys \
    AGENT_LOG_DIR=/var/log/agent-app \
    setsid -f /home/agent-admin/agent-app/bin/agent-app-linux-x86 \
    >> /var/log/agent-app/agent-app.out 2>&1 < /dev/null
```

`AGENT_KEY_PATH`를 원문의 `t_secret.key` 파일 경로가 아니라 `api_keys` 디렉터리로 둔 이유는 아래 [교육장 실행 파일 선택](#교육장-실행-파일-선택)에 적었다.

### logrotate 설정 설치

저장소의 [`config/logrotate.conf`](../config/logrotate.conf)를 root만 고칠 수 있는 위치에 둔다. 실행은 아래 cron이 `agent-admin`으로 맡는다.

```bash
install -d -m 0755 -o root -g root /etc/agent-app
install -m 0644 -o root -g root config/logrotate.conf /etc/agent-app/logrotate.conf
sudo -u agent-admin -H logrotate -d -s /var/log/agent-app/.logrotate.state /etc/agent-app/logrotate.conf
```

마지막 줄은 `-d`(파일을 실제로 옮기지 않고 할 일만 보여 줌)로 `agent-admin`이 설정을 읽을 수 있는지 확인한다.

### cron 등록

`agent-admin`의 crontab을 아래 내용으로 등록한다. 둘째 줄이 logrotate다.

```bash
crontab -u agent-admin - <<'EOF'
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
AGENT_HOME=/home/agent-admin/agent-app
AGENT_PORT=15034
AGENT_LOG_DIR=/var/log/agent-app
MONITOR_PROCESS=agent-app-linux-x86
* * * * * /home/agent-admin/agent-app/bin/monitor.sh >> /var/log/agent-app/cron-monitor.out 2>&1
* * * * * flock /var/log/agent-app/.monitor.lock logrotate -s /var/log/agent-app/.logrotate.state /etc/agent-app/logrotate.conf >> /var/log/agent-app/cron-monitor.out 2>&1
EOF
systemctl enable cron.service
systemctl start cron.service
```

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

#### 로그 파일 권한

`/var/log/agent-app` 디렉터리뿐 아니라 그 안의 `monitor.log`와 잠금 파일 `.monitor.lock`도 `agent-core` 그룹이 읽고 쓸 수 있어야 한다. cron은 `agent-admin`으로 돌고, `monitor.sh` 작성자인 `agent-dev`도 같은 로그에 직접 실행 결과를 남길 수 있어야 하기 때문이다. 그래서 `monitor.sh`는 `umask 007`로 실행되어 새로 만드는 로그·잠금 파일이 0660(`-rw-rw----`)이 된다. `setup-lab.sh`도 이미 있는 `monitor.log`, `.1`~`.9`, `.monitor.lock`을 `agent-core` 그룹 0660으로 맞춘다.

`b4-lab`에서 확인한 결과(2026-12-15 22:34~22:36 KST). `b4-lab-fresh`와 래퍼로 새로 만든 임시 VM `b4-lab-repro`에서도 같은 결과였다.

```text
$ sudo -u agent-dev env AGENT_HOME=... AGENT_PORT=15034 AGENT_LOG_DIR=/var/log/agent-app MONITOR_PROCESS=agent-app-linux-x86 .../monitor.sh
Checking process 'agent-app-linux-x86'... [OK] (PID: 3840)
Checking port 15034... [OK]
firewall: ufw active
[2026-12-15 22:34:32] PID:3840 CPU:7.54% MEM:7.95% DISK_USED:1%
종료 코드: 0 / 로그 줄 수: 87 -> 88
$ sudo -u agent-admin env ... monitor.sh
Checking process 'agent-app-linux-x86'... [OK] (PID: 3840)
Checking port 15034... [OK]
firewall: ufw active
[2026-12-15 22:34:33] PID:3840 CPU:7.39% MEM:7.97% DISK_USED:1%
종료 코드: 0 / 로그 줄 수: 88 -> 89
$ ls -la /var/log/agent-app        # 해당 줄만
-rw-rw---- 1 agent-admin agent-core      0 Dec 15 21:11 .monitor.lock
-rw-rw---- 1 agent-admin agent-core   5829 Dec 15 22:36 monitor.log
```

`agent-test`로 실행하면 `monitor.sh` 자체를 실행할 수 없다(`Permission denied`, 종료 코드 126).

회전은 2026-12-17부터 logrotate가 맡는다. 회전 뒤 새 파일에 `agent-admin`(cron)과 `agent-dev`(직접 실행)가 모두 기록하는 것은 [logrotate 전환 검증](#logrotate-전환-검증-2026-12-17)에서 확인했다.

```text
-rw-rw---- 1 agent-admin agent-core   0 Dec 15 22:34 .monitor.lock
-rw-rw---- 1 agent-admin agent-core  64 Dec 15 22:34 monitor.log
-rw-rw---- 1 agent-dev   agent-core  64 Dec 15 22:34 monitor.log.1
-rw-rw---- 1 agent-admin agent-core  64 Dec 15 22:34 monitor.log.2
```

키 파일 목록(내용은 기록하지 않음): `secret.key`와 `t_secret.key` 모두 `-rw-rw---- 1 agent-admin agent-core`, 19바이트다. 제공 바이너리는 `secret.key`를 읽는다. 원래 과제 문구에 있던 이름은 `t_secret.key`다.

### 제공 앱

환경은 `AGENT_HOME=/home/agent-admin/agent-app`, `AGENT_PORT=15034`, `AGENT_UPLOAD_DIR=/home/agent-admin/agent-app/upload_files`, `AGENT_KEY_PATH=/home/agent-admin/agent-app/api_keys`, `AGENT_LOG_DIR=/var/log/agent-app`로 맞췄다. 실행 출력(`/var/log/agent-app/agent-app.out` 첫 부분):

```text
>>> Starting Agent Boot Sequence...
[1/5] Checking User Account               [OK]
   ... Running as service user 'agent-admin' (uid=1000)
[2/5] Verifying Environment Variables     [OK]
   ... All required Envs correct
[3/5] Checking Required Files             [OK]
   ... Verified 'secret.key' with correct key string.
[4/5] Checking Port Availability          [OK]
   ... Port 15034 is available.
[5/5] Verifying Log Permission            [OK]
   ... Log directory is writable: /var/log/agent-app
------------------------------------------------------------
All Boot Checks Passed!
Agent READY
2026-12-15 21:16:34,361 [INFO] [SafetyGuard] Process priority lowered (nice=10).
2026-12-15 21:16:34,361 [INFO] Agent listening at port 15034
2026-12-15 21:16:34,361 [INFO] === Agent Worker Started ===
```

실행 중인 앱 프로세스가 실제로 받은 환경 변수(`tr '\0' '\n' < /proc/3840/environ | grep ^AGENT_`, 2026-12-15 22:30 확인):

```text
AGENT_HOME=/home/agent-admin/agent-app
AGENT_KEY_PATH=/home/agent-admin/agent-app/api_keys
AGENT_LOG_DIR=/var/log/agent-app
AGENT_PORT=15034
AGENT_UPLOAD_DIR=/home/agent-admin/agent-app/upload_files
```

리슨 확인:

```text
LISTEN 0      1      0.0.0.0:15034 0.0.0.0:* users:(("agent-app-linux",pid=3845,fd=4))
```

### monitor.sh

설치 상태는 `-rwxr-x--- 1 agent-dev agent-core 8851 Dec 15 22:33 /home/agent-admin/agent-app/bin/monitor.sh`다. `agent-admin`으로 위 환경과 `MONITOR_PROCESS=agent-app-linux-x86`를 주고 직접 실행한 결과:

```text
Checking process 'agent-app-linux-x86'... [OK] (PID: 3840)
Checking port 15034... [OK]
firewall: ufw active
[2026-12-15 22:34:33] PID:3840 CPU:7.39% MEM:7.97% DISK_USED:1%
```

종료 코드는 0이었다. `agent-dev`로 실행한 결과는 [로그 파일 권한](#로그-파일-권한)에 있다. 운영 `monitor.log`의 최근 기록(22:34:32·22:34:33은 수동 실행, 나머지는 cron):

```text
[2026-12-15 22:34:02] PID:3840 CPU:6.86% MEM:7.12% DISK_USED:1%
[2026-12-15 22:34:32] PID:3840 CPU:7.54% MEM:7.95% DISK_USED:1%
[2026-12-15 22:34:33] PID:3840 CPU:7.39% MEM:7.97% DISK_USED:1%
[2026-12-15 22:35:02] PID:3840 CPU:7.20% MEM:7.30% DISK_USED:1%
[2026-12-15 22:36:02] PID:3840 CPU:7.36% MEM:7.63% DISK_USED:1%
```

22:36 KST 기준 로그 줄 수는 91줄이었다.

### cron

`sudo crontab -l -u agent-admin`(2026-12-17 logrotate 줄을 넣은 뒤):

```text
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
AGENT_HOME=/home/agent-admin/agent-app
AGENT_PORT=15034
AGENT_LOG_DIR=/var/log/agent-app
MONITOR_PROCESS=agent-app-linux-x86
* * * * * /home/agent-admin/agent-app/bin/monitor.sh >> /var/log/agent-app/cron-monitor.out 2>&1
* * * * * flock /var/log/agent-app/.monitor.lock logrotate -s /var/log/agent-app/.logrotate.state /etc/agent-app/logrotate.conf >> /var/log/agent-app/cron-monitor.out 2>&1
```

아래 `cron-monitor.out`과 줄 수 기록은 2026-12-15 `b4-lab`에서 logrotate 줄을 넣기 전에 확인한 것이다.

최근 `cron-monitor.out`(22:36:02 자동 실행):

```text
Checking process 'agent-app-linux-x86'... [OK] (PID: 3840)
Checking port 15034... [OK]
firewall: ufw active
[2026-12-15 22:36:02] PID:3840 CPU:7.36% MEM:7.63% DISK_USED:1%
```

임계값을 넘긴 자동 실행에서는 경고가 함께 남는다(22:13:03 자동 실행):

```text
Checking process 'agent-app-linux-x86'... [OK] (PID: 3840)
Checking port 15034... [OK]
firewall: ufw active
[WARNING] CPU 22.96% > 20%
[2026-12-15 22:13:03] PID:3840 CPU:22.96% MEM:6.23% DISK_USED:1%
```

로그 줄 수는 2026-12-15 21:14:02 KST에 1에서 2로 늘었다.

### 통제 실험과 실패·경고 경로

아래 결과는 실패·경고 경로를 보려고 일부러 만든 조건에서 확인했다. 임시 로그 디렉터리와 가짜 `meminfo`/`df`/`ufw` 응답을 사용한 실험은 임시 디렉터리에서 실행하고 정리했다. 운영 로그에는 실제 랩 표본만 남겼다.

- 앱을 일부러 멈춘 상태: `[ERROR] Cannot find process: agent-app-linux-x86`, 종료 코드 1, 새 로그 없음.
- 더미 프로세스만 띄워 프로세스 검사만 통과시키고 포트를 닫아 둔 상태: `[ERROR] Cannot verify TCP LISTEN on port 15034`, 종료 코드 1, 새 로그 없음.
- UFW sudo 규칙을 넣기 전 비root로 실행한 상태: `[WARNING] firewall: ufw=unavailable firewalld=unavailable`, 종료 코드 0. sudo 규칙 적용 후 실제 활성 UFW에서는 `firewall: ufw active`, 종료 코드 0.
- CPU 부하를 일부러 준 상태: `[WARNING] CPU 33.44% > 20%`, 종료 코드 0.
- 합성 `meminfo`를 사용한 상태: `[WARNING] MEM 50.00% > 10%`, 종료 코드 0.
- 가짜 `df`를 사용한 상태: `[WARNING] DISK 81% > 80%`, 종료 코드 0.
- 가짜 `ufw`가 `Status: inactive`를 반환하게 한 상태: `[WARNING] firewall: ufw=inactive`, 종료 코드 0.

## 설계 결정

### 프로세스와 포트를 각각 확인한다

프로세스가 살아 있어도 초기화 중이면 포트가 아직 열리지 않았을 수 있고, 포트 상태만으로는 그 앱이 살아 있는지 알 수 없다. 그래서 두 가지를 따로 확인하고 어느 쪽이든 실패하면 종료 코드 1로 끝낸다. 프로세스는 `pgrep -f`로 후보를 찾은 뒤 `/proc/<PID>/cmdline`의 실행 인자를 대조해, `cat agent_app.py`처럼 이름만 같은 명령을 걸러낸다.

### CPU 사용률은 1초 간격으로 두 번 읽어 계산한다

`/proc/stat`의 CPU 값은 부팅 후 누적값이라 한 번 읽어서는 지금 사용률을 알 수 없다. 1초 간격으로 두 번 읽고, 그 사이 전체 증가량 중 유휴(`idle`+`iowait`)를 뺀 비율을 사용률로 쓴다.

### 관제 중 방화벽 상태는 경고만 남긴다

앱이 정상이면 장애 분석에 쓸 자원 로그는 계속 쌓여야 하므로, 방화벽이 꺼져 있거나 상태를 읽을 수 없어도 종료하지 않고 `[WARNING]`만 출력한다. 상태를 읽지 못한 경우를 켜져 있다고 가정하지 않는다. 일반 계정에서 `ufw status`를 읽도록 `agent-core` 그룹에 이 명령 하나만 sudo로 허용했다.

### 로그 기록과 회전을 하나의 잠금으로 묶는다

cron 실행과 수동 실행, logrotate가 겹치면 한 줄을 쓰는 도중에 파일이 옮겨질 수 있다. 그래서 `monitor.sh`는 별도 잠금 파일 `.monitor.lock`에 `flock -x`를 건 채로 기록하고, cron도 같은 파일을 `flock`으로 잡은 뒤 logrotate를 실행한다. 잠금을 로그 파일이 아닌 별도 파일에 거는 이유는 회전으로 `monitor.log`가 `monitor.log.1`로 바뀌어도 같은 대상을 잠그기 위해서다. logrotate는 root가 아닌 `agent-admin`으로 실행한다. 그룹이 쓸 수 있는 로그 폴더에서 root로 파일을 옮기면, 그룹 구성원이 심어 둔 링크를 root 권한으로 따라갈 위험이 있기 때문이다.

### 로그·잠금 파일은 그룹이 함께 쓴다

cron은 `agent-admin`으로, 수동 점검은 작성자 `agent-dev`로 실행한다. 두 계정이 같은 `monitor.log`와 잠금 파일에 써야 하므로 `monitor.sh`는 `umask 007`로 실행되어 새 파일을 0660으로 만든다. `umask 022`나 `027`이면 먼저 파일을 만든 계정만 쓸 수 있다.

## 원문과 다른 부분

| 항목 | 원문 | 구현 | 이유 |
| --- | --- | --- | --- |
| `AGENT_KEY_PATH` | `$AGENT_HOME/api_keys/t_secret.key` 파일 경로 | `$AGENT_HOME/api_keys` 디렉터리 경로, 그 안의 `secret.key` | 제공 실행 파일이 디렉터리 경로를 요구한다. 원문대로 주면 부팅 2단계에서 `Key Path Mismatch`로 실패한다([교육장 실행 파일 선택](#교육장-실행-파일-선택)). `t_secret.key`도 같은 내용으로 만들어 두었다 |
| 점검 대상 프로세스 | `agent_app.py`(또는 제공 앱 파일명) | 기본값 `agent_app.py`, 실행 시 `MONITOR_PROCESS=agent-app-linux-x86` | 제공 앱이 Python 파일이 아니라 Linux 실행 파일이다. cron과 수동 실행에서 실제 파일명을 넘긴다 |
| 화면 출력 | `[HEALTH CHECK]`, `[RESOURCE MONITORING]` 구역과 통계 요약(참고 예시) | 프로세스·포트·방화벽 결과와 로그 한 줄, 임계값 초과 시 `[WARNING]` | 요구 항목은 모두 출력한다. 자원 수치는 로그와 같은 형식의 한 줄로 보여 준다. 통계 요약은 보너스 1(`report.sh`)이 다루는 내용이다 |

## 운영 참고

- **SSH와 최소 권한:** SSH를 20022로 옮기면 기본 포트를 향한 무작위 접속 시도가 줄지만 인증이 강해지는 건 아니다. Root 원격 로그인을 막고 일반 계정으로 접속한 뒤 필요한 작업에만 권한을 높인다.
- **무차별 대입 공격(브루트포스):** 계정 이름과 비밀번호를 자동으로 바꿔 가며 계속 넣어 보는 공격이다. 인터넷의 자동 스캐너는 대부분 22번 포트만 두드리므로 20022로 옮기면 이런 시도가 크게 준다. 하지만 포트 스캔 한 번이면 20022도 드러나고, 찾아낸 공격자는 똑같이 비밀번호를 대입할 수 있다. 포트 변경은 시도 횟수를 줄일 뿐 막지는 못한다. root 차단은 대입할 대상을 줄인다. root는 모든 리눅스에 있는 이름이라 공격자가 비밀번호만 맞히면 되고, 맞히는 순간 서버 전체 권한을 얻는다. root를 막으면 공격자는 일반 계정 이름부터 알아내야 하고, 뚫려도 그 계정 권한까지만 얻는다. 이 실습 VM은 `sshd -T` 기준 `passwordauthentication yes`, `maxauthtries 6`이라 비밀번호 대입 자체는 아직 가능하다. 실제 서버라면 비밀번호 로그인을 끄고 키 인증만 허용하거나, fail2ban처럼 실패가 반복되는 주소를 일정 시간 차단하는 도구를 더한다. 공용 업로드 영역과 키·로그 영역을 분리하면 공용 그룹 구성원도 키와 로그에 접근하지 못한다. 허용과 거부는 실습 계정으로 직접 확인했다.
- **프로세스는 있는데 포트가 안 열릴 때:** 앱 시작 로그에서 오류가 먼저 나왔는지 보고, 앱의 설정 포트와 리슨 주소를 `ss -ltn` 결과와 비교한다. 루프백 주소에만 묶였는지, 같은 포트를 다른 프로세스가 쓰는지, 앱 초기화가 끝났는지를 구분한다. 서버 안에서 리슨이 확인된 뒤 외부 접속만 실패하면 방화벽과 접속 경로를 점검한다. 방화벽은 보통 로컬 리슨 자체가 아니라 외부 연결을 막는다.
- **로그 추가와 보존:** `>`는 대상 파일의 기존 내용을 지우고 쓰지만, `>>`는 마지막에 이어 쓴다. 정상 기록에는 `>>`를 사용한다. 공간이 급하면 우선 별도 보존본을 확보한 뒤 보존 기간이 지난 회전본부터 정리한다. 기록 중인 파일을 직접 삭제하지 않는다. 이후 logrotate 설정의 크기 제한과 보존 개수를 유지하고, `df -h`와 로그 개수·최근 시각을 주기적으로 확인한다.
- **다른 서비스에 적용할 때:** 웹서버라면 실제 실행 파일명(`MONITOR_PROCESS`), 리슨 포트(`AGENT_PORT`), 별도 로그 경로(`AGENT_LOG_DIR`)를 먼저 정한다. 리슨은 응답 성공과 다르므로 HTTP 응답 검사는 별도로 설계한다. CPU·메모리·디스크 임계값은 현재 코드에 고정되어 있어 환경변수만으로 바뀌지 않는다. 서비스에 맞춰 변경한다면 정상 부하를 먼저 관찰하고 경계 조건을 다시 테스트한다.

## 교육장 실행 파일 선택

[코디세이 제공 ZIP](../attachments/agent-app.zip)에는 Python 소스 대신 Linux 실행 파일 두 개가 있다. 교육장 **호스트 macOS가 아니라 실제 Linux 게스트의** `uname -s`, `uname -m`, `cat /etc/os-release`를 먼저 확인한다. `x86_64`면 `agent-app-linux-x86`, `aarch64`/ `arm64`면 `agent-app-linux-arm64`를 쓴다. `__MACOSX` 항목은 실행하지 않는다. 압축을 푼 실행 파일은 저장소 밖의 실습 경로에 둔다.

제공 실행 파일 이름 그대로 쓴다면 `agent-admin`의 수동 점검과 cron 모두에 해당 `MONITOR_PROCESS` 값을 넣는다. 예: x86-64 게스트의 수동 점검은 `MONITOR_PROCESS=agent-app-linux-x86 "$AGENT_HOME/bin/monitor.sh"`. cron에는 실제 절대 스크립트 경로와 계정 환경에 맞는 PATH·로그 경로도 함께 기록한다. `MONITOR_PROCESS`는 보안상 경로가 아니라 파일명만 받는다. `agent_app.py`는 별도 Python 버전이 있는 경우의 기본값이다.

제공 바이너리는 `AGENT_KEY_PATH=/home/agent-admin/agent-app/api_keys`와 그 안의 `secret.key`를 사용한다. 원래 과제 문구는 `AGENT_KEY_PATH`를 `t_secret.key` 파일 경로로 설명했지만, 제공 바이너리는 `api_keys` 디렉터리 경로를 받아 그 안의 `secret.key`를 확인하므로 실습은 바이너리 기준으로 진행했다. 2026-12-15 `b4-lab`(Ubuntu 22.04.5 LTS x86_64, Bash 5.1.16)에서 이 설정으로 직접 실행해 5단계 `[OK]`, `All Boot Checks Passed!`, `Agent READY`, TCP 15034 리슨까지 확인했다. 같은 날 `b4-lab-fresh`에서도 래퍼를 통한 재현으로 같은 부팅 단계와 리슨을 확인했다. 키 내용은 증거에 남기지 않는다.

원문대로 `AGENT_KEY_PATH=/home/agent-admin/agent-app/api_keys/t_secret.key`를 주고 실행하면 2단계에서 멈춘다(2026-12-15 `b4-lab`, 종료 코드 1):

```text
>>> Starting Agent Boot Sequence...
[1/5] Checking User Account               [OK]
   ... Running as service user 'agent-admin' (uid=1000)
[2/5] Verifying Environment Variables     [FAIL]
   >>> Key Path Mismatch. Expected: /home/agent-admin/agent-app/api_keys
[3/5] Checking Required Files             [FAIL]
   >>> Skipped due to previous critical failure.
[4/5] Checking Port Availability          [FAIL]
   >>> Skipped due to previous critical failure.
[5/5] Verifying Log Permission            [FAIL]
   >>> Skipped due to previous critical failure.
--------------------------------------------------
System Boot Failed. Process Terminated.
```

### 교육장 점검 전 확인할 도구
Bash 5.1.16, procps의 `pgrep`, iproute2의 `ss`, util-linux의 `flock`, `awk`, `df`, UFW가 `b4-lab`에서 동작하는 것을 확인했다. `agent-core` 그룹에게 기존 로그 디렉터리(`/var/log/agent-app`, `agent-admin:agent-core` 2770)와 그 안의 `monitor.log`·`.monitor.lock`(0660) 쓰기 권한이 있어야 한다. 비root `monitor.sh`가 UFW 상태를 읽으려면 `/etc/sudoers.d/agent-monitor`에 `%agent-core ALL=(root) NOPASSWD: /usr/sbin/ufw status`만 허용하는 규칙(root:root 0440, `visudo -cf` 통과)이 필요하다. 이 좁은 규칙은 `ufw status` 한 명령만 허용하며, 다른 `sudo` 실행은 비밀번호를 요구하도록 유지한다. 권한이 없어 방화벽 상태를 읽지 못할 때는 활성이라고 가정하지 않고 `firewall: ufw=unavailable` 경고를 남긴다.

잠금과 회전의 관리 범위는 새 로그 디렉터리의 `monitor.log` 및 `.1`~`.9`다. 구형 회전 도구가 만든 로그는 자동 삭제하지 않는다. 프로세스 확인과 TCP LISTEN 확인은 서로 독립된 검사라서, 그 PID가 해당 포트를 열었는지까지 연결해 보지는 않는다.
