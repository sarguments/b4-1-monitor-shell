#!/bin/bash
# B4-1 전용 Ubuntu 22.04 실습 VM을 root로 구성한다. 기존 SSH·방화벽 설정 일부를 변경한다
set -euo pipefail
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export LC_ALL=C

# 실패 원인을 표준 오류로 알리고 실습 구성을 중단한다
fail() {
    printf '[ERROR] %s\n' "$*" >&2
    exit 1
}

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
REPO_ROOT=$(cd -- "$SCRIPT_DIR/.." && pwd -P)
MONITOR_SOURCE="$REPO_ROOT/bin/monitor.sh"
APP_ZIP="$REPO_ROOT/attachments/agent-app.zip"
LOGROTATE_SOURCE="$REPO_ROOT/config/logrotate.conf"

[[ ${EUID} -eq 0 ]] || fail '이 스크립트는 root로 실행해야 합니다'
command -v apt-get >/dev/null 2>&1 || fail 'apt-get을 찾을 수 없습니다 (Ubuntu 22.04 전용)'
[[ -f $MONITOR_SOURCE ]] || fail "모니터 스크립트를 찾을 수 없습니다: $MONITOR_SOURCE"
[[ -f $APP_ZIP ]] || fail "앱 ZIP을 찾을 수 없습니다: $APP_ZIP"
[[ -f $LOGROTATE_SOURCE ]] || fail "logrotate 설정을 찾을 수 없습니다: $LOGROTATE_SOURCE"

ADMIN_USER=agent-admin
DEV_USER=agent-dev
TEST_USER=agent-test
COMMON_GROUP=agent-common
CORE_GROUP=agent-core
ADMIN_HOME=/home/agent-admin
AGENT_HOME="$ADMIN_HOME/agent-app"
AGENT_UPLOAD_DIR="$AGENT_HOME/upload_files"
AGENT_KEY_DIR="$AGENT_HOME/api_keys"
AGENT_BIN_DIR="$AGENT_HOME/bin"
AGENT_LOG_DIR=/var/log/agent-app
AGENT_PORT=15034
SSH_PORT=20022
CRON_LOG="$AGENT_LOG_DIR/cron-monitor.out"
APP_LOG="$AGENT_LOG_DIR/agent-app.out"
LOCK_FILE="$AGENT_LOG_DIR/.monitor.lock"
LOGROTATE_CONF=/etc/agent-app/logrotate.conf
LOGROTATE_STATE="$AGENT_LOG_DIR/.logrotate.state"

DEFAULT_KEY_VALUE='agent_api_key_test'
KEY_VALUE=${B41_KEY_VALUE:-$DEFAULT_KEY_VALUE}
if [[ -z $KEY_VALUE || $KEY_VALUE == *$'\n'* || $KEY_VALUE == *$'\r'* ]]; then
    fail 'B41_KEY_VALUE must be a single non-empty line'
fi

case $(uname -m) in
    x86_64|amd64) APP_MEMBER=agent-app-linux-x86 ;;
    aarch64|arm64) APP_MEMBER=agent-app-linux-arm64 ;;
    *) fail "지원하지 않는 아키텍처입니다: $(uname -m)" ;;
esac
MONITOR_PROCESS="$APP_MEMBER"

declare -a TMP_FILES=()
# 설치가 중단된 경우에도 임시 파일만 정리한다
cleanup_tmp() {
    local tmp
    if (( ${#TMP_FILES[@]} > 0 )); then
        for tmp in "${TMP_FILES[@]}"; do
            rm -f -- "$tmp" 2>/dev/null || true
        done
    fi
}
trap cleanup_tmp EXIT

declare -a missing_packages=()
# 패키지가 설치되지 않았거나 명령을 찾을 수 없을 때만 설치 목록에 넣는다
check_package() {
    local pkg=$1 cmd=$2 status=''
    status=$(dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null || true)
    if [[ $status != 'install ok installed' ]] || ! command -v "$cmd" >/dev/null 2>&1; then
        missing_packages+=("$pkg")
    fi
}
check_package openssh-server sshd
check_package ufw ufw
check_package acl setfacl
check_package cron crontab
check_package logrotate logrotate
check_package unzip unzip
check_package sudo sudo
check_package util-linux flock
check_package procps pgrep
check_package iproute2 ss
check_package coreutils df

if (( ${#missing_packages[@]} > 0 )); then
    printf '[INFO] Installing missing packages: %s\n' "${missing_packages[*]}"
    export DEBIAN_FRONTEND=noninteractive
    apt-get update
    apt-get install -y --no-install-recommends \
        -o Dpkg::Options::="--force-confdef" \
        -o Dpkg::Options::="--force-confold" \
        "${missing_packages[@]}"
fi

command -v systemctl >/dev/null 2>&1 || fail 'systemctl을 찾을 수 없습니다'
command -v sshd >/dev/null 2>&1 || fail 'sshd를 찾을 수 없습니다'
command -v visudo >/dev/null 2>&1 || fail 'visudo를 찾을 수 없습니다'
command -v gpasswd >/dev/null 2>&1 || fail 'gpasswd를 찾을 수 없습니다'
command -v setsid >/dev/null 2>&1 || fail 'setsid를 찾을 수 없습니다'

# 실습에 필요한 그룹이 없을 때만 생성한다
ensure_group() {
    getent group "$1" >/dev/null 2>&1 || groupadd "$1"
}

# 개인 그룹과 홈을 갖는 실습 계정을 준비한다
ensure_user() {
    local user=$1
    ensure_group "$user"
    if ! id -u "$user" >/dev/null 2>&1; then
        useradd --create-home --gid "$user" --shell /bin/bash "$user"
    fi
}

# 기존 그룹을 유지한 채 빠진 소속만 추가한다
ensure_member() {
    local user=$1 group=$2
    if ! id -nG "$user" | tr ' ' '\n' | grep -Fxq -- "$group"; then
        usermod -aG "$group" "$user"
    fi
}

# 테스트 계정에 부여된 불필요한 그룹 소속을 해제한다
remove_member() {
    local user=$1 group=$2
    if id -nG "$user" | tr ' ' '\n' | grep -Fxq -- "$group"; then
        gpasswd -d "$user" "$group" >/dev/null
    fi
}

# 계정과 그룹: 비밀번호는 설정하지 않는다
ensure_group "$COMMON_GROUP"
ensure_group "$CORE_GROUP"
ensure_user "$ADMIN_USER"
ensure_user "$DEV_USER"
ensure_user "$TEST_USER"
ensure_member "$ADMIN_USER" "$COMMON_GROUP"
ensure_member "$ADMIN_USER" "$CORE_GROUP"
ensure_member "$DEV_USER" "$COMMON_GROUP"
ensure_member "$DEV_USER" "$CORE_GROUP"
ensure_member "$TEST_USER" "$COMMON_GROUP"
remove_member "$TEST_USER" "$CORE_GROUP"

# 홈 디렉터리와 ACL: agent-common은 통과만 가능하고 목록은 볼 수 없다
mkdir -p "$ADMIN_HOME"
chown "$ADMIN_USER:$ADMIN_USER" "$ADMIN_HOME"
chmod 0750 "$ADMIN_HOME"
setfacl -m "g:${COMMON_GROUP}:--x,m::r-x" "$ADMIN_HOME"

mkdir -p "$AGENT_HOME" "$AGENT_UPLOAD_DIR" "$AGENT_KEY_DIR" "$AGENT_BIN_DIR" "$AGENT_LOG_DIR"
chown "$ADMIN_USER:$COMMON_GROUP" "$AGENT_HOME"
chmod 0750 "$AGENT_HOME"
chown "$ADMIN_USER:$COMMON_GROUP" "$AGENT_UPLOAD_DIR"
chmod 2770 "$AGENT_UPLOAD_DIR"
chown "$ADMIN_USER:$CORE_GROUP" "$AGENT_KEY_DIR"
chmod 2770 "$AGENT_KEY_DIR"
chown "$DEV_USER:$CORE_GROUP" "$AGENT_BIN_DIR"
chmod 0750 "$AGENT_BIN_DIR"
chown "$ADMIN_USER:$CORE_GROUP" "$AGENT_LOG_DIR"
chmod 2770 "$AGENT_LOG_DIR"

# 키 파일은 내용을 출력하지 않고 같은 한 줄 값을 원자적으로 설치한다
write_key_file() {
    local dest=$1 tmp
    tmp=$(mktemp "$AGENT_KEY_DIR/.key.XXXXXX")
    TMP_FILES+=("$tmp")
    printf '%s\n' "$KEY_VALUE" > "$tmp"
    chown "$ADMIN_USER:$CORE_GROUP" "$tmp"
    chmod 0660 "$tmp"
    mv -f -- "$tmp" "$dest"
}
write_key_file "$AGENT_KEY_DIR/secret.key"
write_key_file "$AGENT_KEY_DIR/t_secret.key"

# ZIP에서 현재 아키텍처의 실행 파일만 추출한다. __MACOSX 항목은 읽지 않는다
# grep -q는 찾자마자 끝나므로, 출력 중이던 unzip이 SIGPIPE로 실패할 수 있다. pipefail에서 오판하지 않게 끝까지 읽는다
if ! unzip -Z1 "$APP_ZIP" | grep -Fx -- "$APP_MEMBER" >/dev/null; then
    fail "ZIP에 $APP_MEMBER 항목이 없습니다: $APP_ZIP"
fi
tmp=$(mktemp "$AGENT_BIN_DIR/.agent-app.XXXXXX")
TMP_FILES+=("$tmp")
if ! unzip -p "$APP_ZIP" "$APP_MEMBER" > "$tmp"; then
    fail "ZIP에서 $APP_MEMBER 추출에 실패했습니다"
fi
[[ -s $tmp ]] || fail "추출한 실행 파일이 비어 있습니다: $APP_MEMBER"
chown "$ADMIN_USER:$CORE_GROUP" "$tmp"
chmod 0750 "$tmp"
mv -f -- "$tmp" "$AGENT_BIN_DIR/$APP_MEMBER"

tmp=$(mktemp "$AGENT_BIN_DIR/.monitor.XXXXXX")
TMP_FILES+=("$tmp")
cp -- "$MONITOR_SOURCE" "$tmp"
chown "$DEV_USER:$CORE_GROUP" "$tmp"
chmod 0750 "$tmp"
mv -f -- "$tmp" "$AGENT_BIN_DIR/monitor.sh"

# SSH: 전용 실습 포트와 root 원격 로그인 금지
install -d -m 0755 -o root -g root /etc/ssh/sshd_config.d
printf 'Port %s\nPermitRootLogin no\n' "$SSH_PORT" > /etc/ssh/sshd_config.d/10-b4-lab.conf
chown root:root /etc/ssh/sshd_config.d/10-b4-lab.conf
chmod 0644 /etc/ssh/sshd_config.d/10-b4-lab.conf
mkdir -p /run/sshd
chmod 0755 /run/sshd
sshd -t || fail 'sshd -t 검증에 실패했습니다'
effective_sshd=$(sshd -T) || fail 'sshd -T 실행에 실패했습니다'
effective_ports=$(awk '$1 == "port" { printf "%s ", $2 }' <<< "$effective_sshd")
[[ $effective_ports == "$SSH_PORT " ]] || fail "sshd 유효 포트가 ${SSH_PORT} 하나가 아닙니다: ${effective_ports:-없음}"
effective_root_login=$(awk '$1 == "permitrootlogin" { print $2; exit }' <<< "$effective_sshd")
[[ $effective_root_login == no ]] || fail "sshd PermitRootLogin이 no가 아닙니다: ${effective_root_login:-없음}"
systemctl enable ssh.service >/dev/null 2>&1 || fail 'ssh 서비스 enable 실패'
systemctl restart ssh.service || fail 'ssh 서비스 restart 실패'
systemctl is-enabled --quiet ssh.service || fail 'ssh 서비스가 enabled 상태가 아닙니다'
systemctl is-active --quiet ssh.service || fail 'ssh 서비스가 active 상태가 아닙니다'

# TCP 연결을 기다리는 포트가 있는지 확인한다
port_is_listening() {
    local port=$1
    ss -H -ltn | awk -v port="$port" '
        $1 == "LISTEN" && $4 ~ (":" port "$") { found = 1 }
        END { exit !found }'
}

# 제한 시간 안에 지정 포트가 열렸는지 반복 확인한다
wait_port() {
    local port=$1
    local timeout_seconds=$2
    local deadline=$((SECONDS + timeout_seconds))
    while (( SECONDS < deadline )); do
        if port_is_listening "$port"; then
            return 0
        fi
        sleep 0.5
    done
    return 1
}

wait_port "$SSH_PORT" 10 || fail "sshd가 ${SSH_PORT}/tcp 포트에서 대기하지 않습니다"

# 영문 상태 표에서 두 포트만 모든 출발지에 열렸는지 확인한다. 규칙은 변경하지 않는다
validate_ufw_status() {
    awk -v ssh="$1/tcp" -v app="$2/tcp" '
        NF == 0 { next }
        # 열 맞춤용 공백을 하나로 줄여 표 머리글과 규칙을 구분한다
        { $1 = $1 }
        !table && $0 == "Status: active" { active++; next }
        !table && $0 == "Default: deny (incoming), allow (outgoing), deny (routed)" { policy++; next }
        !table && /^Logging: (off|on( \((low|medium|high|full)\))?)$/ { next }
        !table && $0 == "New profiles: skip" { next }
        !table && $0 == "To Action From" { table = 1; next }
        table == 1 && $0 == "-- ------ ----" { table = 2; next }
        table != 2 { exit 1 }
        {
            sub(/ #.*/, "")
            # IPv6는 대상과 출발지에 모두 (v6)가 붙어 동작·방향 열이 한 칸 밀린다
            v6 = ($2 == "(v6)")
            if (v6) {
                if (NF != 6 || $6 != "(v6)") exit 1
                has_v6 = 1
            } else if (NF != 4) exit 1
            target = $1
            action = $(2 + v6)
            direction = $(3 + v6)
            source = $(4 + v6)
            if (target != "Anywhere" && (target !~ /^[1-9][0-9]*\/(tcp|udp)$/ || target + 0 > 65535)) exit 1
            if (source != "Anywhere" || action !~ /^(ALLOW|DENY|REJECT|LIMIT)$/) exit 1
            if (direction == "OUT" || direction == "FWD") next
            if (direction != "IN") exit 1

            # 다른 포트를 막는 규칙은 무관하지만 전체 또는 필수 포트 차단은 충돌이다
            required = (target == ssh || target == app)
            if (action == "DENY" || action == "REJECT") {
                if (required || target == "Anywhere") exit 1
                next
            }
            if (!required || action != "ALLOW") exit 1
            allowed[target, v6]++
        }
        END {
            if (active != 1 || policy != 1 || table != 2) exit 1
            if (allowed[ssh, 0] != 1 || allowed[app, 0] != 1) exit 1
            if (has_v6 && (allowed[ssh, 1] != 1 || allowed[app, 1] != 1)) exit 1
        }'
}

# UFW: 전용 실습 기본 정책과 허용 포트만 추가한다. 기존 규칙은 삭제하지 않는다
ufw default deny incoming >/dev/null
ufw default allow outgoing >/dev/null
ufw default deny routed >/dev/null
ufw allow "$SSH_PORT/tcp" >/dev/null
ufw allow "$AGENT_PORT/tcp" >/dev/null
ufw --force enable >/dev/null
ufw_status=$(LC_ALL=C ufw status verbose 2>&1) || fail 'ufw status verbose 실행에 실패했습니다'
validate_ufw_status "$SSH_PORT" "$AGENT_PORT" <<< "$ufw_status" \
    || fail 'UFW 활성 상태·기본 정책·수신 허용 범위를 확인하지 못했습니다. 기존 규칙은 삭제하지 않았습니다. ufw status verbose 결과를 확인하세요'

# sudoers: monitor.sh를 실행할 수 있는 agent-core 그룹(agent-admin·agent-dev)에게
# ufw status 한 명령만 비밀번호 없이 허용한다
install -d -m 0750 -o root -g root /etc/sudoers.d
UFW_BIN=$(command -v ufw)
[[ $UFW_BIN == /* ]] || fail 'ufw 절대 경로를 확인하지 못했습니다'
tmp=$(mktemp /etc/sudoers.d/.agent-monitor.XXXXXX)
TMP_FILES+=("$tmp")
printf '%%%s ALL=(root) NOPASSWD: %s status\n' "$CORE_GROUP" "$UFW_BIN" > "$tmp"
chown root:root "$tmp"
chmod 0440 "$tmp"
visudo -cf "$tmp" >/dev/null || fail 'agent-monitor sudoers 검증에 실패했습니다'
mv -f -- "$tmp" /etc/sudoers.d/agent-monitor
chown root:root /etc/sudoers.d/agent-monitor
chmod 0440 /etc/sudoers.d/agent-monitor

SUDO_BIN=$(command -v sudo)
ID_BIN=$(command -v id)
for user in "$ADMIN_USER" "$DEV_USER"; do
    sudo -u "$user" -H "$SUDO_BIN" -n "$UFW_BIN" status >/dev/null 2>&1 \
        || fail "$user의 허용된 sudo 명령이 실패했습니다: $UFW_BIN status"
    if sudo -u "$user" -H "$SUDO_BIN" -n "$ID_BIN" >/dev/null 2>&1; then
        fail "$user에게 허용 범위 밖 sudo 권한이 있습니다"
    fi
done
if sudo -u "$TEST_USER" -H "$SUDO_BIN" -n "$UFW_BIN" status >/dev/null 2>&1; then
    fail "$TEST_USER에게 ufw status sudo 권한이 있습니다"
fi

# logrotate: 설정은 root만 고칠 수 있게 두고, 실행은 agent-admin cron이 맡는다
# /etc/logrotate.d에 두지 않는 이유: 시스템 logrotate는 하루 한 번 잠금 없이 돌기 때문이다
install -d -m 0755 -o root -g root "${LOGROTATE_CONF%/*}"
install -m 0644 -o root -g root "$LOGROTATE_SOURCE" "$LOGROTATE_CONF"
sudo -u "$ADMIN_USER" -H logrotate -d -s "$LOGROTATE_STATE" "$LOGROTATE_CONF" >/dev/null 2>&1 \
    || fail "agent-admin으로 logrotate 설정 점검에 실패했습니다: $LOGROTATE_CONF"

# cron: agent-admin의 crontab은 이 실습 정의로 교체한다(중복/수동 항목 방지)
cron_file=$(mktemp /tmp/b41-crontab.XXXXXX)
TMP_FILES+=("$cron_file")
cat > "$cron_file" <<EOF
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
AGENT_HOME=$AGENT_HOME
AGENT_PORT=$AGENT_PORT
AGENT_LOG_DIR=$AGENT_LOG_DIR
MONITOR_PROCESS=$MONITOR_PROCESS
* * * * * $AGENT_HOME/bin/monitor.sh >> $CRON_LOG 2>&1
* * * * * flock $LOCK_FILE logrotate -s $LOGROTATE_STATE $LOGROTATE_CONF >> $CRON_LOG 2>&1
EOF
chown "$ADMIN_USER:$ADMIN_USER" "$cron_file"
chmod 0600 "$cron_file"
crontab -u "$ADMIN_USER" "$cron_file"
cmp -s <(crontab -l -u "$ADMIN_USER") "$cron_file" || fail 'agent-admin crontab 설치 확인에 실패했습니다'

systemctl enable cron.service >/dev/null 2>&1 || fail 'cron 서비스 enable 실패'
if ! systemctl is-active --quiet cron.service; then
    systemctl start cron.service || fail 'cron 서비스 start 실패'
fi
systemctl is-enabled --quiet cron.service || fail 'cron 서비스가 enabled 상태가 아닙니다'
systemctl is-active --quiet cron.service || fail 'cron 서비스가 active 상태가 아닙니다'

touch "$CRON_LOG" "$APP_LOG"
chown "$ADMIN_USER:$CORE_GROUP" "$CRON_LOG" "$APP_LOG"
chmod 0660 "$CRON_LOG" "$APP_LOG"

# monitor.sh의 로그·잠금 파일: agent-core 그룹이 함께 쓸 수 있게 0660으로 맞춘다
# 이미 있는 파일도 같은 권한으로 맞춘다. 심볼릭 링크는 건드리지 않는다
for f in "$AGENT_LOG_DIR/monitor.log" "$AGENT_LOG_DIR/.monitor.lock"; do
    [[ -e $f || -L $f ]] || install -m 0660 -o "$ADMIN_USER" -g "$CORE_GROUP" /dev/null "$f"
done
for f in "$AGENT_LOG_DIR/monitor.log" "$AGENT_LOG_DIR"/monitor.log.{1..9} "$AGENT_LOG_DIR/.monitor.lock"; do
    [[ -f $f && ! -L $f ]] || continue
    chgrp "$CORE_GROUP" "$f"
    chmod 0660 "$f"
done

# 후보 프로세스의 실제 실행 파일명이 제공 앱 이름과 같은지 확인한다
app_is_running() {
    local pid arg
    local -a pids=()
    mapfile -t pids < <(pgrep -u "$ADMIN_USER" -f -- "$APP_MEMBER" 2>/dev/null || true)
    (( ${#pids[@]} > 0 )) || return 1
    for pid in "${pids[@]}"; do
        [[ $pid =~ ^[0-9]+$ ]] || continue
        [[ -r /proc/$pid/cmdline ]] || continue
        arg=''
        if IFS= read -r -d '' arg < "/proc/$pid/cmdline"; then
            [[ ${arg##*/} == "$APP_MEMBER" ]] && return 0
        fi
    done
    return 1
}

# 제한 시간 안에 앱 프로세스와 TCP 대기 포트가 모두 확인되는지 검사한다
wait_app_ready() {
    local timeout_seconds=$1
    local deadline=$((SECONDS + timeout_seconds))
    while (( SECONDS < deadline )); do
        if app_is_running && port_is_listening "$AGENT_PORT"; then
            return 0
        fi
        sleep 0.5
    done
    return 1
}

# 앱: 이미 실행 중이면 유지하고, 아니면 agent-admin으로 분리 실행한다
if app_is_running; then
    printf '[INFO] Existing %s process kept running\n' "$APP_MEMBER"
else
    printf '[INFO] Starting %s as %s\n' "$APP_MEMBER" "$ADMIN_USER"
    sudo -u "$ADMIN_USER" -H env \
        AGENT_HOME="$AGENT_HOME" \
        AGENT_PORT="$AGENT_PORT" \
        AGENT_UPLOAD_DIR="$AGENT_UPLOAD_DIR" \
        AGENT_KEY_PATH="$AGENT_KEY_DIR" \
        AGENT_LOG_DIR="$AGENT_LOG_DIR" \
        setsid -f "$AGENT_BIN_DIR/$APP_MEMBER" >> "$APP_LOG" 2>&1 < /dev/null \
        || fail 'agent-app 시작 명령에 실패했습니다'
fi

if ! wait_app_ready 15; then
    printf '[ERROR] agent-app이 15초 안에 %s/tcp에서 준비되지 않았습니다\n' "$AGENT_PORT" >&2
    if [[ -f $APP_LOG ]]; then
        tail -n 30 -- "$APP_LOG" >&2 || true
    fi
    exit 1
fi

# 한 번 점검을 실행해 비root sudoers, 방화벽, 앱, 포트가 함께 동작하는지 확인한다
if monitor_output=$(sudo -u "$ADMIN_USER" -H env \
    AGENT_HOME="$AGENT_HOME" \
    AGENT_PORT="$AGENT_PORT" \
    AGENT_LOG_DIR="$AGENT_LOG_DIR" \
    MONITOR_PROCESS="$MONITOR_PROCESS" \
    "$AGENT_BIN_DIR/monitor.sh" 2>&1); then
    :
else
    rc=$?
    printf '%s\n' "$monitor_output" >&2
    fail "monitor.sh 실행이 실패했습니다 (exit $rc)"
fi
if ! grep -Fxq 'firewall: ufw active' <<< "$monitor_output"; then
    printf '%s\n' "$monitor_output" >&2
    fail 'monitor.sh에서 firewall: ufw active를 확인하지 못했습니다'
fi

printf '\n[OK] B4-1 lab environment is ready\n'
printf '  - accounts: %s, %s in %s; %s, %s in %s; %s in %s only\n' \
    "$ADMIN_USER" "$DEV_USER" "$CORE_GROUP" "$ADMIN_USER" "$DEV_USER" "$COMMON_GROUP" "$TEST_USER" "$COMMON_GROUP"
printf '  - agent home: %s\n' "$AGENT_HOME"
printf '  - app binary: %s (%s, port %s)\n' "$AGENT_BIN_DIR/$APP_MEMBER" "$APP_MEMBER" "$AGENT_PORT"
printf '  - ssh: port %s, PermitRootLogin no\n' "$SSH_PORT"
printf '  - ufw: active, allowed %s/tcp and %s/tcp\n' "$SSH_PORT" "$AGENT_PORT"
printf '  - sudoers: /etc/sudoers.d/agent-monitor -> %s status\n' "$UFW_BIN"
printf '  - cron: %s, every minute (monitor.sh, logrotate)\n' "$ADMIN_USER"
printf '  - logrotate: %s, size 10M, rotate 9\n' "$LOGROTATE_CONF"
printf '  - monitor: exit 0, firewall: ufw active\n'
