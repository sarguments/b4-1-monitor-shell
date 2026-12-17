# B4-1 컴퓨터가 알아서 자기 상태를 점검하게 만들기

코디세이 제공 앱의 실행 여부와 TCP 포트가 연결을 기다리는 상태인지 각각 확인하는 Bash 스크립트다. 점검을 통과하면 시스템 자원 사용량 한 줄을 기록한다. `bin/monitor.sh`는 SSH(원격 터미널 접속)·방화벽·계정 설정과 cron(정해진 주기로 명령을 실행하는 스케줄러) 등록을 변경하지 않는다. 실습 환경의 SSH·방화벽·계정·cron 설정은 별도 프로비저닝(실습 서버의 계정·설정을 한 번에 준비하는 일) 스크립트 `scripts/setup-lab.sh`가 담당한다.

**시작점:** [`bin/monitor.sh`](bin/monitor.sh)는 Linux에서 한 번 점검하고 종료한다. 실행 전에 아래 [실행 환경 확인](#실행-환경-확인)부터 본다.

**검증 상태:** 테스트 20건(관제 9건, 구성 11건)이 `python3 -B -m unittest discover -s tests -q`로 통과한다. Ubuntu 22.04.5 LTS x86_64 격리 VM에서 세 번 실측했다. 2026-12-15 `b4-lab`에서는 SSH(20022 포트, root 로그인 거부), UFW 방화벽(활성, 20022/15034만 허용), 계정·그룹·ACL(파일마다 사용자·그룹별 권한을 따로 주는 기능) 접근 제어, 제공 앱 부팅과 15034 포트 대기, `monitor.sh` 정상/실패/경고, `agent-admin` cron 매분 실행을 확인했다. 같은 날 래퍼로 새로 만든 `b4-lab-fresh`에서도 같은 항목을 재현했다. 2026-12-16에는 방화벽 판정과 로그 준비 절차를 바꾼 `849779a`를 새 VM `b4-lab-849779a`에서 다시 구성해, 재실행 시 기존 로그 보존과 범위 밖 UFW 규칙이 있을 때의 중단까지 확인했다. 2026-12-17에는 같은 VM에서 로그 회전을 logrotate로 바꾼 구성을 다시 적용해, 10 MiB 경계 회전과 10개 유지, cron 자동 실행을 확인했다. 증거는 [실습 안내와 증거표](docs/B4-1-verification.md)에 있다.

**보너스:** 보너스 과제(`report.sh`, 날짜별 로그 보존 정책)는 수행하지 않았다.

## 주요 파일과 폴더

- [`bin/monitor.sh`](bin/monitor.sh): 한 번 점검하고 로그를 남기는 실행 스크립트다.
- [`config/logrotate.conf`](config/logrotate.conf): `monitor.log`를 10 MiB에서 회전하고 10개까지만 남기는 logrotate 설정이다.
- [`attachments/`](attachments/): Linux에서 실행할 코디세이 제공 앱 ZIP이다.
- [`docs/B4-1-verification.md`](docs/B4-1-verification.md): 실습 환경 설정과 확인 결과를 기록한 증거표다.
- [`scripts/setup-lab.sh`](scripts/setup-lab.sh): Ubuntu 22.04 전용 실습 환경 프로비저닝 스크립트다.
- [`scripts/create-b4-lab.sh`](scripts/create-b4-lab.sh): macOS+OrbStack(맥에서 리눅스 VM을 띄우는 앱)에서 새 격리 VM을 만들어 `setup-lab.sh`를 실행하는 래퍼(다른 스크립트를 대신 불러 주는 스크립트)다.
- [`tests/test_monitor.py`](tests/test_monitor.py): 맥에서도 실행할 수 있는 모의 점검 테스트다.

## 실습 환경 재현

`bin/monitor.sh`는 점검과 로그 기록만 담당한다. 실습 계정·SSH·방화벽·cron·앱 실행까지 구성하려면 전용 스크립트를 쓴다.

- [`scripts/setup-lab.sh`](scripts/setup-lab.sh): Ubuntu 22.04 게스트(VM 안의 OS)에서 직접 실행하는 프로비저닝 스크립트다. 필요한 패키지 설치, 계정·그룹, 디렉터리 권한·ACL, 키 파일, 제공 앱과 `monitor.sh` 설치, SSH·UFW·sudo 규칙·cron 설정, 앱 실행과 monitor 점검 1회까지 처리한다. 여러 번 실행해도 앱 프로세스·UFW 규칙·cron을 중복으로 만들지 않는다. 실제로 실행하는 설정 명령은 [증거표의 설정 명령 기록](docs/B4-1-verification.md#설정-명령-기록)에 값을 풀어 옮겼다.
- [`scripts/create-b4-lab.sh`](scripts/create-b4-lab.sh): macOS+OrbStack 호스트에서 격리된 Ubuntu 22.04 amd64 VM(4G, 2 CPU)을 새로 만들고 스크립트·바이너리·제공 앱 ZIP을 업로드해 `sudo -n bash /tmp/b41/scripts/setup-lab.sh`를 실행하는 래퍼다. 기본 머신 이름은 `b4-lab-repro`이며 만든 VM을 자동으로 삭제하지 않는다.

macOS+OrbStack 호스트에서는 래퍼로 재현한다. 같은 이름의 VM이 이미 있으면 실패한다.

```bash
./scripts/create-b4-lab.sh b4-lab-repro
```

Ubuntu 22.04 게스트 콘솔에서 직접 구성할 때는 저장소 루트에서 root 권한으로 실행한다.

```bash
sudo bash scripts/setup-lab.sh
```

**준비물:** 래퍼는 macOS와 OrbStack, 독립 실행은 Ubuntu 22.04와 Bash가 필요하다. 운영 장비가 아닌 전용 VM과 복구 콘솔에 접근할 수 있어야 한다.

**주의 사항:**
- SSH가 20022 포트로 재시작되고 root 원격 로그인이 막히며, UFW 기본 정책이 바뀌고 20022/tcp·15034/tcp가 허용된다.
- `agent-admin` crontab은 통째로 실습 정의로 교체된다. 기존 항목은 남지 않는다.
- 기존 UFW 규칙은 지우거나 초기화하지 않는다. 20022/tcp·15034/tcp 외의 수신 허용, 충돌 또는 판정할 수 없는 규칙이 있으면 구성을 중단한다. 이미 적용한 설정은 자동으로 되돌리지 않는다.
- 앱은 `agent-admin` 소유로 백그라운드에서 시작되고 로그는 `/var/log/agent-app/agent-app.out`에 남는다.
- 키 파일은 테스트용 기본값으로 만들거나 `B41_KEY_VALUE`로 바꿀 수 있으며, 키 값은 화면이나 로그에 출력하지 않는다.

2026-12-15 OrbStack에서 `./scripts/create-b4-lab.sh b4-lab-fresh`로 새 VM을 만들어 위 절차를 재현했다. 상세 출력과 검증 결과는 [실습 안내와 증거표](docs/B4-1-verification.md)의 `b4-lab-fresh` 절에 정리했다.

## 실행 환경 확인

Ubuntu 22.04 LTS 또는 동등한 Linux 환경과 Bash를 사용한다. 관제 대상은 코디세이가 제공한 앱이다. 실제 Linux 게스트에서 다음 명령으로 배포판과 아키텍처를 확인한다.

```bash
uname -s
uname -m
cat /etc/os-release
bash --version
```

`uname -s`는 `Linux`여야 한다. [제공 앱 ZIP](attachments/agent-app.zip)에 x86·ARM64용 실행 파일이 들어 있다. [실습 안내](docs/B4-1-verification.md)에서 아키텍처에 맞는 파일과 `MONITOR_PROCESS` 값을 확인한다. 실측 증거는 Linux 실습 VM(`b4-lab`, `b4-lab-fresh`)에서 얻었다.

제공 바이너리는 `AGENT_KEY_PATH`로 `api_keys` **디렉터리** 경로(`/home/agent-admin/agent-app/api_keys`)를 받고 그 안의 `secret.key`를 읽는다. 실습에서도 이 설정으로 앱을 실행했으며 키 파일 내용은 기록하지 않는다. 반면 원래 과제 문구는 `AGENT_KEY_PATH`를 `t_secret.key` 파일 경로로 설명했다. 실습의 `api_keys` 아래에는 두 파일 `secret.key`와 `t_secret.key`가 모두 있으며, 앱이 읽는 것은 바이너리 기준인 `secret.key`다.

## 한 번 실행하면 무엇을 확인하는가?

1. **앱과 포트를 따로 확인한다.** 이름이 비슷한 다른 명령을 걸러내기 위해 앱의 실행 인자를 대조한다. 기본 TCP 포트 `15034`가 `LISTEN`(포트가 연결을 기다리는 상태)인지도 별도로 확인한다. 앱은 실행 중이어도 포트 준비가 안 됐을 수 있다. 그 PID(프로세스 번호)가 해당 포트를 열었는지까지 연결해 보지는 않는다.
2. **방화벽 상태와 시스템 자원을 확인한다.** 비root 계정에서는 `sudo -n ufw status`로 UFW 상태를 읽으므로 `/etc/sudoers.d/agent-monitor`의 좁은 sudo 규칙(`agent-core` 그룹인 `agent-admin`·`agent-dev`에게 `/usr/sbin/ufw status`만 비밀번호 없이 허용)이 필요하다. 규칙이 없거나 상태를 읽을 수 없으면 활성으로 추정하지 않고 `firewall: ufw=unavailable ...` 경고를 남긴다. Linux CPU 카운터는 누적값이라 기본 1초 간격으로 두 번 읽고 차이로 그 구간의 사용률을 계산한다. 메모리와 루트 파일시스템 사용률도 읽는다. 로그에 앱 PID가 함께 찍히지만 CPU·메모리 수치는 앱 하나가 아닌 시스템 전체 기준이다.
3. **표본 한 줄을 기록하고 종료한다.** 기본 로그는 `/var/log/agent-app/monitor.log`이다. 동시에 실행되더라도 기록이 섞이지 않게 잠금 파일 `.monitor.lock`을 잡고 한 줄을 덧붙인다. 회전(현재 로그를 `monitor.log.1`로 밀어내고 새 파일로 시작)은 `monitor.sh`가 하지 않고 logrotate가 맡는다([로그 회전과 급증 대응](#로그-회전과-급증-대응)). 로그·잠금 파일은 `umask 007`(새 파일에서 다른 사용자 권한을 빼는 설정)로 만들어 0660(소유자·그룹만 읽기·쓰기)이 되므로, cron을 돌리는 `agent-admin`과 직접 실행하는 `agent-dev`가 같은 `agent-core` 그룹으로 함께 기록할 수 있다. 매분 반복은 `agent-admin`의 cron이 담당한다.

### 앱 이름을 찾은 뒤에도 확인이 필요한 이유

예를 들어 `agent_app.py`를 점검할 때 `pgrep -f`는 전체 명령줄을 검색한다. `python3 agent_app.py`와 `cat agent_app.py` 모두 후보가 될 수 있다. [monitor.sh](bin/monitor.sh)의 `is_agent`는 `/proc/<PID>/cmdline`에서 실행 파일과 인자를 나눠 읽어 두 번째 후보를 걸러낸다. 실습용 실행 파일을 직접 구동했다면 첫 인자의 파일명을 비교한다.

그다음 `ss -H -ltn | awk ...`에서 `ss`가 대기 중인 TCP 포트를 나열하고 `awk`가 각 줄의 상태와 주소를 검사한다. `set -o pipefail`을 켜 두어 `ss`가 출력을 일부 내고 실패해도 그 결과를 정상으로 처리하지 않는다.

수동 점검과 예약 실행이 겹치면 `flock -x 9`로 한 번에 한 실행만 로그 크기를 확인하고 기록한다. 9는 잠금 파일을 열어 둔 번호다. 로그를 `monitor.log.1`로 옮겨도 두 실행이 계속 같은 파일을 잠글 수 있도록 잠금 파일을 따로 둔다.

### 사용률 계산

- **CPU 사용률(%):** `100 × (전체 증가량 − 유휴 증가량) / 전체 증가량`. 두 번 읽은 누적값에서 각각 증가량을 구한다. 유휴에는 입출력을 기다린 시간(`iowait`)도 포함한다. 예를 들어 전체 카운터가 100칸, 유휴 카운터가 70칸 늘면 CPU가 실제로 일한 비율은 30%다.
- **메모리 사용률(%):** `100 × (MemTotal − MemAvailable) / MemTotal`. `MemTotal`은 전체 메모리, `MemAvailable`은 새 작업에 사용할 수 있는 메모리 추정값이다. 예를 들어 전체 1,000 KiB 중 880 KiB를 쓸 수 있으면 사용률은 12%다.
- CPU·메모리의 화면 표시값은 소수 둘째 자리까지 반올림하지만, 경고 여부는 반올림 전 값으로 판단한다.

## 수동 점검과 결과 읽기

앱이 실행 중이고 `AGENT_HOME`과 로그 디렉터리가 설정된 실습 환경에서 실행한다. 아래는 x86-64용 이름을 쓰는 예다. ARM64라면 `MONITOR_PROCESS`만 `agent-app-linux-arm64`로 바꾼다.

```bash
MONITOR_PROCESS=agent-app-linux-x86 "$AGENT_HOME/bin/monitor.sh"
echo "종료 코드: $?"
tail -n 1 "${AGENT_LOG_DIR:-/var/log/agent-app}/monitor.log"
```

정상적으로 점검과 기록이 끝나면 종료 코드가 `0`이고 아래 형식의 **새 로그 한 줄**이 추가된다. 화면에는 프로세스·포트·방화벽 확인 결과가 먼저 나오고, 마지막 줄에 기록한 로그와 같은 내용이 나온다. 숫자와 시각은 형식을 보여 주는 예시이며, 2026-12-15 `b4-lab` 실측에서는 프로세스 OK, 포트 OK, `firewall: ufw active` 뒤에 표본 한 줄이 기록되고 종료 코드 `0`이었다.

```text
Checking process 'agent-app-linux-x86'... [OK] (PID: 4242)
Checking port 15034... [OK]
firewall: ufw active
[2026-01-01 09:00:00] PID:4242 CPU:6.50% MEM:8.00% DISK_USED:42%
```

| 상황 | 예상 결과 |
| --- | --- |
| 앱 프로세스가 없음 | `[ERROR] Cannot find process: agent-app-linux-x86`, 종료 코드 `1`, 새 로그 없음 |
| 앱은 있지만 TCP 15034가 열려 있지 않음 | `[ERROR] Cannot verify TCP LISTEN on port 15034`, 종료 코드 `1`, 새 로그 없음 |
| 방화벽이 비활성이거나 상태 확인 불가, 또는 CPU 20%·메모리 10%·디스크 80% 초과 | `[WARNING]`. 다른 필수 점검과 기록이 성공하면 종료 코드 `0`과 새 로그 한 줄 |

실패 후 `tail`에 이전 기록이 보일 수 있으니 종료 코드와 로그 시각을 함께 확인한다.

## 로그 회전과 급증 대응

**회전 방식.** 원문은 "logrotate 사용 또는 스크립트 로직 구현" 중 하나를 고르게 한다. 이 저장소는 리눅스에서 로그 회전에 흔히 쓰는 logrotate를 쓴다. 설정은 [`config/logrotate.conf`](config/logrotate.conf)이고 `setup-lab.sh`가 `/etc/agent-app/logrotate.conf`(root 소유 0644)로 설치한다.

```text
/var/log/agent-app/monitor.log {
    size 10M
    rotate 9
    missingok
    notifempty
    nocompress
    create 0660 agent-admin agent-core
}
```

- `size 10M`: 크기가 10 MiB(10,485,760바이트)에 이르면 회전한다. 날짜와 관계없이 크기만 본다.
- `rotate 9`: 이전 로그는 `monitor.log.1`~`.9`만 남기고 그보다 오래된 것은 지운다. 현재 파일까지 최대 10개다.
- `create 0660 agent-admin agent-core`: 새 `monitor.log`도 `agent-admin`과 `agent-dev`가 함께 쓸 수 있게 만든다.

logrotate는 `agent-admin` cron이 `monitor.sh`와 함께 매분 돌린다.

```text
* * * * * flock /var/log/agent-app/.monitor.lock logrotate -s /var/log/agent-app/.logrotate.state /etc/agent-app/logrotate.conf >> /var/log/agent-app/cron-monitor.out 2>&1
```

`flock`으로 `monitor.sh`와 같은 잠금 파일을 잡으므로 한 줄을 쓰는 도중에 파일이 옮겨지지 않는다. 회전 검사가 1분마다라서 현재 파일은 10 MiB보다 그 1분 동안 쌓인 줄(보통 한 줄)만큼 더 커질 수 있다. 설정을 `/etc/logrotate.d`에 넣지 않은 이유는 시스템 logrotate가 하루 한 번, 이 잠금 없이 root로 돌기 때문이다. 하루 한 번으로는 10 MiB 기준을 제때 지키기도 어렵다. `.logrotate.state`는 logrotate가 마지막으로 처리한 시각을 적어 두는 상태 파일이다.

**`>`와 `>>`.** `>`는 대상 파일의 기존 내용을 지우고 쓰고, `>>`는 마지막에 이어 쓴다. 누적 로그와 cron 출력(`>> /var/log/agent-app/cron-monitor.out`)에는 항상 `>>`를 쓴다.

**로그가 갑자기 늘 때**

1. **즉시 정리(단기).** `df -h`로 디스크가 얼마나 찼는지 본다(`monitor.sh`도 80%를 넘으면 경고한다). 남겨야 할 회전본은 다른 곳에 복사해 두고 오래된 것부터 지운다. 예: `rm /var/log/agent-app/monitor.log.9`. 앱 출력 `agent-app.out`은 다르다. 앱이 파일을 열어 둔 채 계속 쓰고 있어서 `rm`으로 지워도 앱이 멈출 때까지 공간이 돌아오지 않는다. 이 파일은 `: > /var/log/agent-app/agent-app.out`으로 내용만 비운다.
2. **회전 조정(중기).** 같은 일이 되풀이되면 `config/logrotate.conf`의 `size`나 `rotate`를 줄이고 `setup-lab.sh`로 다시 설치한다. cron은 원문이 매분 실행을 요구하니 주기는 건드리지 않는다. 앱 출력 때문에 늘어난 거라면 그 로그를 따로 정리한다.
3. **감시(지속).** `df -h`, 로그 파일 개수, 마지막 기록 시각을 주기적으로 확인하고, `monitor.sh`의 디스크 경고가 연속으로 나오는지 cron 출력에서 본다.

## 검증

아래 명령은 가상 Linux 지표를 쓰는 관제 테스트 9건과 UFW 출력 예시·임시 로그 파일·logrotate 설정을 쓰는 [구성 테스트](tests/test_setup.py) 11건을 실행한다. 2026-12-15 `b4-lab`·`b4-lab-fresh`와 2026-12-16·17 `b4-lab-849779a`의 Ubuntu 실측은 [실습 안내와 증거표](docs/B4-1-verification.md)에 있다. 변경한 방화벽 판정과 로그 준비 절차는 `b4-lab-849779a`에서 확인했다.

```sh
python3 -B -m unittest discover -s tests -q
```
