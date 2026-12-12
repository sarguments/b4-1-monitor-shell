# B4-1 컴퓨터가 알아서 자기 상태를 점검하게 만들기

코딧세이 AI 올인원 본과정 B4-1 미션 저장소입니다.

## 소재
스마트팩토리·로봇을 소재로 삼는다. 공장 엣지 노드(설비 제어 피시)가 자기 상태를 스스로 점검하게 만든다. 디스크·메모리·프로세스·로그를 주기적으로 확인하는 흐름을 다룬다.
미션 요구사항과 제약은 원문을 그대로 따르고, 소재는 데이터·예시·문구 범위에서만 바꾼다.

## 범위
Ubuntu·SSH·UFW·계정/권한·monitor.sh(Bash 전용)·cron 관제 자동화

## 개발 환경
Ubuntu 22.04 LTS 또는 동등 리눅스 환경과 Bash를 사용합니다. 제공된 Python 앱은 관제 대상입니다.
접속할 실습 환경과 배포판 버전은 착수 시 확인해 기록합니다.

### 새 환경에서 준비

Git을 설치한 뒤 새 기기에서 저장소를 받습니다.

```bash
git clone https://github.com/sarguments/b4-1-monitor-shell.git
cd b4-1-monitor-shell
```

실습에 사용할 리눅스 환경에 접속한 뒤, 그 안에서 확인합니다. macOS 호스트에서 실행한 결과는 리눅스 환경 확인으로 보지 않습니다.

```bash
uname -s
cat /etc/os-release
bash --version
```

`uname -s`가 `Linux`이고 Ubuntu 22.04 LTS 또는 동등 환경인지 확인합니다. 계정·권한·SSH·방화벽·cron 설정은 미션에서 직접 수행합니다.

## 준비 상태
Docker와 Colima 설치를 확인했습니다. 리눅스 실습 환경은 아직 실행하지 않았습니다. 계정·권한·SSH·방화벽·환경변수·cron 설정과 관제 스크립트는 미션 수행 과정에서 직접 작성합니다.

## 현재 구현과 검증 범위

`bin/monitor.sh`는 점검을 한 번 수행하는 Bash 스크립트입니다. 운영 중 설정을 변경하지 않으며 반복 실행은 실습 환경의 cron이 담당합니다. 교육장용 실행 파일 선택, `MONITOR_PROCESS`, 검증과 구술 설명은 [실습 증거표](docs/B4-1-verification.md)를 참고하세요. 아래 테스트는 가상 리눅스 지표와 도구 응답을 사용하므로 실제 교육장 설정을 인증하지 않습니다.

```sh
python3 -B -m unittest discover -s tests -v
```
