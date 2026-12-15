## 1. Monitor
- [x] 1.1 Check the agent PID and listening TCP endpoint.
- [x] 1.2 Read CPU, memory and root disk; report nonfatal thresholds and firewall state.
- [x] 1.3 Serialize logging and bound log retention.
## 2. Verification
- [x] 2.1 Run fixture tests.
- [x] 2.2 Verify SSH, firewall, least privilege, app boot and cron on the intended Linux guest.

> 완료 표시는 Bash 구현, fixture 테스트 8건 통과, 2026-12-15 Ubuntu 22.04.5 LTS(x86_64, Bash 5.1.16) 격리 실습 환경 `b4-lab`의 SSH·UFW·계정/ACL·제공 앱 부팅·monitor·cron 실측 증거 기준이다. 코디세이 플랫폼 PASS는 별도 확인 대상이다.
