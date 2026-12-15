#!/bin/bash
# 한 번 점검하고 종료한다. 반복 실행은 cron에서 담당한다
set -u
# ss가 실패해도 뒤의 awk만 성공하면 오류를 놓칠 수 있어 파이프 앞쪽의 실패도 반영한다.
set -o pipefail
export LC_ALL=C
# 새로 만드는 로그·잠금 파일을 0660으로 둔다. agent-admin(cron)과 agent-dev(수동)가 같은 agent-core 그룹으로 함께 쓴다
umask 007

port=${AGENT_PORT:-15034}
process=${MONITOR_PROCESS:-agent_app.py}
log_dir=${AGENT_LOG_DIR:-/var/log/agent-app}
proc_root=${MONITOR_PROC_ROOT:-/proc}
interval=${MONITOR_SAMPLE_SECONDS:-1}
limit=${MONITOR_ROTATE_BYTES:-10485760}
firewall=${MONITOR_FIREWALL:-auto}

# 오류를 표준 오류에 출력하고 점검을 종료 코드 1로 중단한다
fail() { printf '[ERROR] %s\n' "$1" >&2; exit 1; }
# 경고를 표준 오류에 출력하되 점검을 중단하지 않는다
warn() { printf '[WARNING] %s\n' "$1" >&2; }

# 사용 가능한 방화벽의 활성 상태를 확인한다. 확인 불가와 비활성은 경고만 남긴다
check_firewall() {
    local name result state summary=''
    for name in "$@"; do
        state=unavailable
        case $name in
            ufw)
                local -a ufw_status=(ufw status)
                (( EUID == 0 )) || ufw_status=(sudo -n "${ufw_status[@]}")
                if result=$("${ufw_status[@]}" 2>/dev/null); then
                    case ${result%%$'\n'*} in
                        'Status: active') state=active ;;
                        'Status: inactive') state=inactive ;;
                    esac
                fi ;;
            firewalld)
                if result=$(firewall-cmd --state 2>/dev/null) && [[ $result == running ]]; then
                    state=active
                elif [[ $result == 'not running' ]]; then
                    state=inactive
                fi ;;
        esac
        if [[ $state == active ]]; then
            printf 'firewall: %s active\n' "$name"
            return
        fi
        # 서비스가 켜져 있어도 실제 방화벽 규칙을 확인한 것은 아니다
        if [[ $state == unavailable ]] && systemctl is-active --quiet "$name.service" 2>/dev/null; then
            state='unavailable (service active)'
        fi
        summary+=" $name=$state"
    done
    warn "firewall:$summary"
}

# 두 누적 표본의 차이로 CPU 사용률을 계산하고 임계값 초과 여부와 함께 출력한다
cpu_usage() {
    local before after
    read -r before < "$proc_root/stat" || return 1
    sleep "$interval" || return 1
    read -r after < "$proc_root/stat" || return 1

    # guest와 guest_nice는 이미 user와 nice에 포함된다. 이 계산에서는 CPU가 디스크 입출력을 기다린 시간(iowait)도 유휴 시간에 더한다
    # awk의 NR은 입력 줄 번호다. 첫 줄과 둘째 줄의 누적값을 따로 모아 두 표본 사이의 사용률을 구한다.
    printf '%s\n%s\n' "$before" "$after" | awk '
        NR == 1 { fields = NF }
        $1 != "cpu" || NF < 5 || NF != fields { exit 1 }
        {
            for (i = 2; i <= NF; i++) {
                if ($i !~ /^[0-9]+$/) exit 1
                if (i <= 9) total[NR] += $i
            }
            idle[NR] = $5 + $6
        }
        NR == 2 {
            elapsed = total[2] - total[1]
            busy = elapsed - (idle[2] - idle[1])
            if (elapsed <= 0 || busy < 0 || busy > elapsed) exit 1
            pct = 100 * busy / elapsed
            printf "%.2f %d\n", pct, (pct > 20)
        }'
}

# 전체 메모리에서 사용 가능한 양을 빼 사용률과 임계값 초과 여부를 출력한다
memory_usage() {
    awk '
        $1 == "MemTotal:" || $1 == "MemAvailable:" {
            if (NF != 3 || $2 !~ /^[0-9]+$/ || $3 != "kB" || seen[$1]++) exit 1
            kb[$1] = $2
        }
        END {
            total = kb["MemTotal:"] + 0
            available = kb["MemAvailable:"] + 0
            if (total <= 0 || !seen["MemAvailable:"] || available > total) exit 1
            pct = 100 * (total - available) / total
            printf "%.2f %d\n", pct, (pct > 10)
        }' "$proc_root/meminfo"
}

# 루트 파일시스템의 사용률을 정수로 출력한다
disk_usage() {
    df -P / | awk '
        NR == 2 && NF >= 6 && $NF == "/" && $(NF-1) ~ /^[0-9]+%$/ && length($(NF-1)) <= 4 {
            print $(NF-1) + 0
            found = 1
        }
        END { if (!found) exit 1 }'
}

# 기록 전 크기 한도를 확인한다. 한 줄을 더하면 초과할 때 잠금 안에서 로그를 회전한다
append_sample() {
    local log="$log_dir/monitor.log" lock="$log_dir/.monitor.lock"
    local size=0 bytes=$((${#1} + 1)) file i
    (( bytes <= limit )) || fail 'Sample exceeds MONITOR_ROTATE_BYTES'
    [[ ! -L $lock && ( ! -e $lock || -f $lock ) ]] || fail "Invalid lock: $lock"
    # 파일 번호 9로 잠금 파일을 열어 둔다. flock -x는 앞선 실행이 잠금을 놓을 때까지 기다린다.
    exec 9>>"$lock" || fail "Cannot open lock: $lock"
    flock -x 9 || fail "Cannot acquire lock: $lock"

    # 교체되는 로그가 아닌 별도 파일에 잠금을 걸고, 크기 확인부터 기록까지 보호한다
    for file in "$log" "$log".{1..9}; do
        [[ ! -L $file && ( ! -e $file || -f $file ) ]] || fail "Invalid log: $file"
    done
    if [[ -f $log ]]; then
        size=$(wc -c < "$log") || fail "Cannot measure log: $log"
    fi
    if (( size + bytes > limit )); then
        for ((i = 8; i >= 1; i--)); do
            [[ -f $log.$i ]] || continue
            mv -f -- "$log.$i" "$log.$((i + 1))" || fail "Cannot rotate $log.$i"
        done
        mv -f -- "$log" "$log.1" || fail "Cannot rotate $log"
    fi
    printf '%s\n' "$1" >> "$log" || fail "Cannot append to $log"
}

[[ $port =~ ^[1-9][0-9]{0,4}$ ]] && (( port <= 65535 )) || fail 'Invalid AGENT_PORT'
[[ $process =~ ^[[:alnum:]_.-]+$ ]] || fail 'MONITOR_PROCESS must be a filename'
[[ $interval =~ ^([0-9]*[.])?[0-9]+$ ]] || fail 'Invalid MONITOR_SAMPLE_SECONDS'
[[ $limit =~ ^[1-9][0-9]{0,17}$ ]] || fail 'Invalid MONITOR_ROTATE_BYTES'
case $firewall in
    auto) backends=(ufw firewalld) ;;
    ufw|firewalld) backends=("$firewall") ;;
    *) fail 'Invalid MONITOR_FIREWALL' ;;
esac

# 경로와 인자를 허용하되 백업 파일이나 비슷한 이름은 제외한다
pattern="(^|[[:space:]/])${process//./[.]}([[:space:]]|$)"
pids=$(pgrep -f -- "$pattern") || fail "Cannot find process: $process"
# pgrep은 후보만 찾는다. 관련 없는 명령도 앱 이름을 데이터 인자로 받을 수 있다
# 제공 실행 파일은 argv[0](실행 프로그램 이름)에서 확인한다
# .py는 Python의 스크립트 인자만 비교한다. 옵션 값이나 -c/-m 실행은 제외한다
# 후보 PID의 실제 실행 인자가 지정한 앱과 일치하면 성공 상태를 반환한다
is_agent() {
    local arg exe index=0
    # /proc의 cmdline은 인자를 널 문자로 구분한다. -d ''로 읽으면 경로 속 공백이 보존된다.
    while IFS= read -r -d '' arg; do
        if (( index == 0 )); then
            exe=${arg##*/}
            [[ $exe == "$process" ]] && return 0
            [[ $process == *.py && $exe =~ ^python([23]([.][0-9]+)?)?$ ]] || return 1
            index=1
            continue
        fi
        case $arg in
            -u|-B|-I|-S|-E|-s|-q|-P|-O|-OO|-b|-bb) continue ;;
            --) IFS= read -r -d '' arg || return 1 ;;
            -*) return 1 ;;
        esac
        [[ ${arg##*/} == "$process" ]]
        return
    done < "$proc_root/$1/cmdline"
    return 1
}

pid=
while IFS= read -r candidate_pid; do
    [[ $candidate_pid =~ ^[1-9][0-9]*$ ]] || continue
    if is_agent "$candidate_pid" 2>/dev/null; then
        pid=$candidate_pid
        break
    fi
done <<< "$pids"
[[ -n $pid ]] || fail "Cannot verify process command line: $process"
printf "Checking process '%s'... [OK] (PID: %s)\n" "$process" "$pid"
ss -H -ltn | awk -v port="$port" '
    $1 == "LISTEN" && $4 ~ (":" port "$") { found = 1 }
    END { exit !found }' || fail "Cannot verify TCP LISTEN on port $port"
printf 'Checking port %s... [OK]\n' "$port"

check_firewall "${backends[@]}"
cpu_result=$(cpu_usage) || fail 'Cannot measure CPU from /proc/stat'
mem_result=$(memory_usage) || fail 'Cannot measure MEM from /proc/meminfo'
disk=$(disk_usage) || fail 'Cannot measure DISK from df -P /'
# 표시값은 반올림하되 경고는 반올림 전의 값을 기준으로 한다
read -r cpu cpu_high <<< "$cpu_result"
read -r mem mem_high <<< "$mem_result"
(( cpu_high )) && warn "CPU $cpu% > 20%"
(( mem_high )) && warn "MEM $mem% > 10%"
(( disk > 80 )) && warn "DISK $disk% > 80%"

timestamp=$(date '+%Y-%m-%d %H:%M:%S') || fail 'Cannot read time'
sample="[$timestamp] PID:$pid CPU:$cpu% MEM:$mem% DISK_USED:$disk%"
append_sample "$sample"
printf '%s\n' "$sample"
