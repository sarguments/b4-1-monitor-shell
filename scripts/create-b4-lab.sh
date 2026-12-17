#!/bin/bash
# OrbStack 호스트에서 격리된 Ubuntu 22.04 amd64 B4-1 실습 VM을 만들고
# setup-lab.sh를 실행한다. 기존 머신은 덮어쓰거나 삭제하지 않는다.
set -euo pipefail

fail() {
    printf '[ERROR] %s\n' "$*" >&2
    exit 1
}

usage() {
    cat <<'EOF'
Usage: scripts/create-b4-lab.sh [MACHINE_NAME]

Create an isolated Ubuntu 22.04 amd64 OrbStack machine and provision the B4-1 lab.
MACHINE_NAME defaults to b4-lab-repro. Existing machines are never overwritten.
EOF
}

if (( $# > 1 )); then
    usage >&2
    exit 2
fi
case ${1:-} in
    -h|--help)
        usage
        exit 0
        ;;
esac

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
REPO_ROOT=$(cd -- "$SCRIPT_DIR/.." && pwd -P)
SETUP_SOURCE="$REPO_ROOT/scripts/setup-lab.sh"
MONITOR_SOURCE="$REPO_ROOT/bin/monitor.sh"
APP_ZIP="$REPO_ROOT/attachments/agent-app.zip"
LOGROTATE_SOURCE="$REPO_ROOT/config/logrotate.conf"

DEFAULT_MACHINE=b4-lab-repro
MACHINE=${1:-$DEFAULT_MACHINE}
[[ $MACHINE =~ ^[a-z0-9][a-z0-9._-]*$ ]] \
    || fail "유효하지 않은 머신 이름입니다: $MACHINE (소문자 영숫자로 시작하는 이름만 허용)"

command -v orbctl >/dev/null 2>&1 || fail 'orbctl을 찾을 수 없습니다 (OrbStack이 필요합니다)'
command -v base64 >/dev/null 2>&1 || fail 'base64를 찾을 수 없습니다'
[[ -f $SETUP_SOURCE ]] || fail "설치 스크립트를 찾을 수 없습니다: $SETUP_SOURCE"
[[ -f $MONITOR_SOURCE ]] || fail "모니터 스크립트를 찾을 수 없습니다: $MONITOR_SOURCE"
[[ -f $APP_ZIP ]] || fail "앱 ZIP을 찾을 수 없습니다: $APP_ZIP"
[[ -f $LOGROTATE_SOURCE ]] || fail "logrotate 설정을 찾을 수 없습니다: $LOGROTATE_SOURCE"

existing_machines=$(orbctl list -q) || fail 'orbctl list 실행에 실패했습니다 (OrbStack 상태를 확인하세요)'
if grep -Fxq -- "$MACHINE" <<< "$existing_machines"; then
    fail "이미 존재하는 머신입니다: $MACHINE (덮어쓰지 않습니다)"
fi

printf '[INFO] Creating isolated Ubuntu 22.04 amd64 machine: %s\n' "$MACHINE"
orbctl create --isolated --arch amd64 --memory 4G --cpus 2 ubuntu:22.04 "$MACHINE"

cleanup_remote() {
    orbctl run -m "$MACHINE" rm -rf /tmp/b41 >/dev/null 2>&1 || true
}
trap cleanup_remote EXIT

printf '[INFO] Waiting for %s to be ready\n' "$MACHINE"
ready=0
last_arch=''
deadline=$((SECONDS + 180))
while (( SECONDS < deadline )); do
    if last_arch=$(orbctl run -m "$MACHINE" uname -m 2>/dev/null); then
        if [[ $last_arch == x86_64 ]]; then
            ready=1
            break
        elif [[ -n $last_arch ]]; then
            fail "생성된 머신 아키텍처가 x86_64가 아닙니다: $last_arch"
        fi
    fi
    sleep 2
done
(( ready )) || fail "머신 준비 확인 시간이 초과되었습니다: $MACHINE"

os_release=$(orbctl run -m "$MACHINE" bash -c '. /etc/os-release && printf "%s:%s" "${ID:-}" "${VERSION_ID:-}"' 2>/dev/null) \
    || fail '머신 OS 정보를 확인하지 못했습니다'
[[ $os_release == ubuntu:22.04 ]] \
    || fail "예상한 Ubuntu 22.04가 아닙니다: ${os_release:-unknown}"

orbctl run -m "$MACHINE" mkdir -p /tmp/b41/scripts /tmp/b41/bin /tmp/b41/attachments /tmp/b41/config \
    || fail '게스트 임시 디렉터리를 만들지 못했습니다'

upload_file() {
    local src=$1 dest=$2
    printf '[INFO] Uploading %s -> %s\n' "$src" "$dest"
    if ! base64 < "$src" | orbctl run -m "$MACHINE" bash -c "base64 -d > $dest"; then
        fail "파일을 게스트로 복사하지 못했습니다: $src"
    fi
}

upload_file "$SETUP_SOURCE" /tmp/b41/scripts/setup-lab.sh
upload_file "$MONITOR_SOURCE" /tmp/b41/bin/monitor.sh
upload_file "$LOGROTATE_SOURCE" /tmp/b41/config/logrotate.conf
upload_file "$APP_ZIP" /tmp/b41/attachments/agent-app.zip

printf '[INFO] Running setup-lab.sh as root on %s\n' "$MACHINE"
if ! orbctl run -m "$MACHINE" sudo -n bash /tmp/b41/scripts/setup-lab.sh; then
    fail 'setup-lab.sh 실행에 실패했습니다'
fi

cleanup_remote
trap - EXIT

cat <<EOF
[OK] $MACHINE created and provisioned. The VM was not deleted.

Verification commands:
  orbctl run -m $MACHINE sudo sshd -T | grep -E '^(port|permitrootlogin) '
  orbctl run -m $MACHINE sudo ufw status verbose
  orbctl run -m $MACHINE id agent-admin
  orbctl run -m $MACHINE sudo tail -n 5 /var/log/agent-app/agent-app.out
  orbctl run -m $MACHINE sudo -u agent-admin -H env AGENT_HOME=/home/agent-admin/agent-app AGENT_PORT=15034 AGENT_LOG_DIR=/var/log/agent-app MONITOR_PROCESS=agent-app-linux-x86 /home/agent-admin/agent-app/bin/monitor.sh
EOF
