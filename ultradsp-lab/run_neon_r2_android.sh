#!/system/bin/sh
# UltraDSP NextGen R2: offline, no audio effect registration or system tuning.
set -eu
umask 077
export LC_ALL=C
SRC=${1:-/sdcard/Download/ultradsp-arm64-lab}
LOG=/sdcard/Download/UltraDSP_NEON_R2_$(date +%Y%m%d_%H%M%S)_$$.txt
TMP=
cleanup() { [ -z "$TMP" ] || rm -rf "$TMP"; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
run() (
    set -eu
    echo "SCOPE=OFFLINE_LAB_V8_ONLY"
    date
    [ "$(id -u)" = 0 ] || { echo "BLOCKED_ROOT"; exit 1; }
    [ "$(getprop ro.product.model)" = SM-S908E ] || { echo "BLOCKED_MODEL"; exit 1; }
    [ "$(getprop ro.build.PDA)" = S908EXXSEGZH4 ] || { echo "BLOCKED_FIRMWARE"; exit 1; }
    [ "$(getenforce)" = Enforcing ] || { echo "BLOCKED_SELINUX"; exit 1; }
    [ "$(uname -m)" = aarch64 ] || exit 1
    [ -f "$SRC/SHA256SUMS" ] && [ -f "$SRC/udsp_neon_compare" ] || { echo "BLOCKED_ARTIFACT_MISSING=$SRC"; exit 1; }
    hash=$(awk '$2=="udsp_neon_compare" {v=$1;n++} END{if(n==1 && length(v)==64 && v !~ /[^0-9a-f]/) print v;else exit 1}' "$SRC/SHA256SUMS")
    cp "$SRC/udsp_neon_compare" "$TMP/bench"
    actual=$(sha256sum "$TMP/bench")
    [ "${actual%% *}" = "$hash" ] || { echo "BLOCKED_HASH"; exit 1; }
    chmod 700 "$TMP/bench"
    echo "SHA256=$hash"
    echo "KERNEL=$(uname -r)"
    temp_ok() {
        t=$(cat /sys/class/power_supply/battery/temp)
        case "$t" in ''|*[!0-9]*) echo "BLOCKED_TEMP_SENSOR"; return 1;; esac
        echo "BATTERY_TEMP_DECI_C=$t"
        [ "$t" -lt 390 ] || { echo "BLOCKED_TEMP_GE_39C"; return 1; }
        [ "$(cat /sys/class/power_supply/battery/status)" = Discharging ] || { echo "BLOCKED_NOT_DISCHARGING"; return 1; }
    }
    temp_ok || exit 1
    command -v taskset >/dev/null || { echo "BLOCKED_TASKSET"; exit 1; }
    count=0
    for p in /sys/devices/system/cpu/cpufreq/policy[0-9]*; do
        [ -r "$p/related_cpus" ] || continue
        cpu=
        for n in $(cat "$p/related_cpus"); do
            case "$n" in 0|1|2|3|4|5|6|7) ;; *) continue;; esac
            online=/sys/devices/system/cpu/cpu$n/online
            if [ ! -e "$online" ] || [ "$(cat "$online")" = 1 ]; then cpu=$n; break; fi
        done
        [ -n "$cpu" ] || { echo "SKIP_NO_ONLINE_CPU=$p"; continue; }
        temp_ok || exit 1
        mask=$(printf '%x' "$((1 << cpu))")
        echo "=== POLICY=${p##*/} CPU=$cpu MASK=$mask ==="
        taskset "$mask" "$TMP/bench" --bench > "$TMP/result" 2>&1 || { cat "$TMP/result"; exit 1; }
        cat "$TMP/result"
        grep -qx 'PASS_NEON_EQUIVALENCE=1' "$TMP/result" || exit 1
        awk '/^ROUND=/{n++;if(NF!=4)bad=1} END{exit !(n==5&&!bad)}' "$TMP/result" || exit 1
        temp_ok || exit 1
        count=$((count+1))
    done
    [ "$count" -eq 3 ] || { echo "BLOCKED_INCOMPLETE_CLUSTERS=$count"; exit 1; }
    echo "CLUSTERS_TESTED=$count"
    echo "PASS_OFFLINE_BENCHMARK=1"
    echo "LIVE_AUDIO_EQUIVALENCE=NOT_TESTED"
    echo "ENERGY_SAVINGS=NOT_MEASURED"
    echo "SYSTEM_SETTINGS_WRITES=0"
)
TMP=$(mktemp -d /data/local/tmp/udsp-r2.XXXXXX)
set +e
run > "$LOG" 2>&1
rc=$?
set -e
cat "$LOG"
echo "LOG=$LOG"
exit "$rc"
