## 1. Monitor
- [x] 1.1 Check the agent PID and listening TCP endpoint.
- [x] 1.2 Read CPU, memory and root disk; report nonfatal thresholds and firewall state.
- [x] 1.3 Serialize logging and bound log retention.
## 2. Verification
- [x] 2.1 Run fixture tests.
- [x] 2.2 Verify SSH, firewall, least privilege, app boot and cron on the intended Linux guest.

> 완료 표시는 Bash 구현, fixture 테스트 9건 통과, 2026-12-15 Ubuntu 22.04.5 LTS(x86_64, Bash 5.1.16) 격리 실습 환경 `b4-lab`의 SSH·UFW·계정/ACL·제공 앱 부팅·monitor·cron 실측 증거 기준이다.

## 3. 실습 구성 재검증
- [x] 3.1 수동 준비 절차의 기존 로그·회전본·잠금 보존, 누락 파일 생성, 링크·특수 파일 거부를 임시 디렉터리에서 확인한다.
- [x] 3.2 UFW 영문 상태 예시로 기본 정책, 수신 허용 규칙, 주소 계열과 중단 조건을 검증하고 기존 관제 테스트를 다시 실행한다.
- [ ] 3.3 사용자 직접 재현 및 제출 전 확인: 전용 Ubuntu 실습 환경에서 변경한 구성 절차와 README를 직접 실행하고 UFW 실제 출력, 로그 내용·파일 번호·그룹 권한, 앱 기동과 매분 기록을 대조한다. 위 12월 15일 실측은 변경 후 재확인을 대신하지 않는다.

> 2026-12-16 로컬 확인: `python3 -B -m unittest discover -s tests -q` 관제 9건·구성 9건 통과. 구성 테스트에서는 소유자·그룹 변경을 모의 처리하고 실제 UFW나 설치 스크립트를 실행하지 않았다.
>
> 2026-12-16 Ubuntu 재검증: 새 VM `b4-lab-849779a`(Ubuntu 22.04.5)에서 `849779a`의 구성, 재실행 보존, 범위 밖 UFW 규칙 중단, 수동 로그 준비 절차, 매분 cron을 확인했다([증거표](../../../docs/B4-1-verification.md#b4-lab-849779a-재검증-2026-12-16)). 3.3의 사용자 직접 재현은 별도로 남는다.
