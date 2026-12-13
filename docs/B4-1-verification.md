# B4-1 구현 설명과 실습 증거표

아래 표는 제출 증거가 아니라 **실제 Ubuntu 실습 후 채울 양식**이다. 포트 제어·계정 생성·cron 설치는 스크립트가 하지 않는다. SSH/방화벽을 원격으로 바꾸기 전 기존 세션과 복구 콘솔을 확보하고, 운영 장비가 아닌 전용 실습 환경만 사용한다.

| 요구 | 확인할 것 | 상태 |
| --- | --- | --- |
| SSH | 유효 설정의 20022 포트와 PermitRootLogin no, 20022 실제 리슨 및 일반 계정 재접속 | 실습 필요 |
| 방화벽 | 실제 사용 중인 UFW 또는 firewalld; 허용 TCP 20022·15034와 기본 인바운드 차단 | 실습 필요 |
| 계정·그룹 | agent-admin/dev/test의 id. agent-test는 공용, admin/dev만 core | 실습 필요 |
| 파일·디렉터리 | upload_files는 공용 그룹 쓰기, api_keys·/var/log/agent-app은 core만 접근. agent-test를 통한 접근 거부 확인 | 실습 필요 |
| 제공 앱 | 일반 계정 5단계 [OK], Agent READY, TCP 15034 실제 리슨 | 실습 필요 |
| monitor.sh | agent-dev:agent-core, 750. 정상 로그·서비스 중단 시 exit 1·방화벽 경고·자원 임계값과 로그 회전 검증 | 실습 필요 |
| cron | agent-admin으로 매분 실행. 명시적 PATH와 로그 디렉터리, 시작 전/1~2분 후 로그 줄 수 비교 | 실습 필요 |

키 파일은 내용이나 계정 자격 증명을 증거에 넣지 않는다. 호스트에서 실행한 fixture 테스트는 Linux 설정 증거가 아니다.

## 구술 준비

- **프로세스와 LISTEN을 둘 다 확인하는 이유:** PID가 있어도 서비스 포트가 아직 열리지 않을 수 있다. 반대로 포트 상태만으로는 지정 앱 프로세스가 살아 있는지 알 수 없다.
- **CPU 두 샘플을 쓰는 이유:** `/proc/stat`은 누적 카운터라 한 번의 값만으로는 최근 사용률을 구할 수 없다. 구간별 전체·유휴 증가량으로 계산한다.
- **방화벽 경고를 종료 조건과 분리한 이유:** 앱이 동작하면 장애 분석용 자원 로그가 필요하다. 방화벽 상태를 읽을 수 없는 경우는 활성으로 추정하지 않는다.
- **파일 잠금과 회전을 같이 쓰는 이유:** 겹친 cron 실행이 동시에 같은 로그를 회전하거나 덮지 않도록 회전과 append를 한 잠금으로 묶는다.

## 교육장 실행 파일 선택

[코디세이 제공 ZIP](../attachments/agent-app.zip)에는 Python 소스 대신 Linux 실행 파일 두 개가 있다. 교육장 **호스트 macOS가 아니라 실제 Linux 게스트의** `uname -s`, `uname -m`, `cat /etc/os-release`를 먼저 확인한다. `x86_64`면 `agent-app-linux-x86`, `aarch64`/ `arm64`면 `agent-app-linux-arm64`를 쓴다. `__MACOSX` 항목은 실행하지 않는다. 압축을 푼 실행 파일은 저장소 밖의 실습 경로에 둔다.

제공 실행 파일 이름 그대로 쓴다면 `agent-admin`의 수동 점검과 cron 모두에 해당 `MONITOR_PROCESS` 값을 넣는다. 예: x86-64 게스트의 수동 점검은 `MONITOR_PROCESS=agent-app-linux-x86 "$AGENT_HOME/bin/monitor.sh"`. cron에는 실제 절대 스크립트 경로와 계정 환경에 맞는 PATH·로그 경로도 함께 기록한다. `MONITOR_PROCESS`는 보안상 경로가 아니라 파일명만 받는다. `agent_app.py`는 별도 Python 버전이 있는 경우의 기본값이다.

ZIP의 ELF 헤더만 확인했다. 공식 부팅 5단계, 배포판·게스트 아키텍처, 부팅 후 점검 및 cron 누적은 교육장 환경에서 실제 실행하기 전까지 미확인이다.

### 교육장 점검 전 확인할 도구
Bash, procps의 `pgrep`, iproute2의 `ss`, util-linux의 `flock`, `awk`, `df`와 실제 방화벽 백엔드가 필요하다. `agent-admin`에게 기존 로그 디렉터리 쓰기 권한이 있어야 한다. 권한이 없어 방화벽 상태를 읽지 못할 때는 활성이라고 가정하지 않고 경고한다.

잠금과 회전의 관리 범위는 새 로그 디렉터리의 `monitor.log` 및 `.1`~`.9`다. 구형 회전 도구가 만든 로그는 자동 삭제하지 않는다. 프로세스 실행 인자와 TCP LISTEN은 별개의 검사다. 포트를 해당 PID가 열었는지는 Linux 실습에서 별도 확인한다.
