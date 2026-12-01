#!/system/bin/sh
# UltraMobile X65 Ultimate | GZH4 | runtime, execução única.
# Uso: apply | rollback [shs-stats|ctl-log|ipa-clock|ipa-napi|gaming-hub].
# O launcher confere o SHA-256 do arquivo inteiro. Este campo cobre todas
# as linhas, exceto a própria linha SELF_SHA. É integridade, não assinatura.
SELF_SHA=7d2dff36d20f22fbb67977c7c2e1dee250bf8988219a3dd8077834123718a16d
NODE_SHA=4d02b93c45655887a2b60975930ee758dc44b1384631961b51a87ed8d9709514
QMAP_SHA=0bbf807d5f669aa1a0f30c51cfd0762ff9ef7f869cf48599d6e21a26c29d09ea
PATH=/system/bin:/system/xbin:/vendor/bin
export PATH LC_ALL=C
umask 077
D=/data/adb/ultramobile_x65_ultimate
ROOTADB=/data/adb
LOCAL=/data/local/tmp
DL=/sdcard/Download
SYS=/sys
PROC=/proc
PKGLIST=/data/system/packages.list
SH=/system/bin/sh
PACKAGE=com.samsung.android.game.gamehome
KEYS='shs-stats ctl-log ipa-clock ipa-napi gaming-hub'
REVERSE='gaming-hub ipa-napi ipa-clock ctl-log shs-stats'
KREL=5.10.236-android12-9-31998796-abS908EXXSEGZH4
ACTION=apply
SELECT=all
NS=existing
A=0 FORWARD=0 K=0 S=0 F=0 WIPA=0 WCPU=0 WCTL=0 WPKG=0 REST=0
RB=NOT_REQUESTED
SE=unknown
T=
J=$D/journal
I=$D/inflight
REPORT=
RC=0

log() { printf '%s\n' "$*"; }
keep() { K=$((K+1)); log "[KEEP] $*"; }
skip() { S=$((S+1)); log "[SKIP] $*"; }
fail() { F=$((F+1)); log "[FAILED] $*"; }
exists() { [ -e "$1" ] || [ -L "$1" ]; }
private_dir() { [ -d "$1" ] && [ ! -L "$1" ] && [ "$(stat -c '%u:%a' "$1" 2>/dev/null)" = 0:700 ]; }
private_file() { [ -f "$1" ] && [ ! -L "$1" ] && [ "$(stat -c '%u:%a:%h' "$1" 2>/dev/null)" = 0:600:1 ]; }
make_dir() { exists "$1" || mkdir -m 700 "$1" || return 1; private_dir "$1"; }
digest() { local x; x=$(sha256sum "$1") || return 1; printf '%s\n' "${x%% *}"; }
flush() { fsync "$1" 2>/dev/null || sync; }
valid_key() { case "$1" in shs-stats|ctl-log|ipa-clock|ipa-napi|gaming-hub) return 0;; *) return 1;; esac; }
valid_pair() { case "$1:$2:$3" in shs-stats:1:0|ctl-log:2:1|ctl-log:3:1|ipa-clock:0:1|ipa-napi:0:1|gaming-hub:0:3) return 0;; *) return 1;; esac; }
count_write() {
    case "$1" in ipa-*) WIPA=$((WIPA+1));; ctl-log) WCTL=$((WCTL+1));;
        shs-stats) WCPU=$((WCPU+1));; gaming-hub) WPKG=$((WPKG+1));; esac
}
summary() {
    printf 'APPLIED_COUNT=%s\nKEEP_COUNT=%s\nSKIP_COUNT=%s\nFAILED_COUNT=%s\n' "$A" "$K" "$S" "$F"
    printf 'FORWARD_CONFIRMED_COUNT=%s\n' "$FORWARD"
    printf 'MODEM_WRITES=0\nRADIO_HAL_WRITES=0\nIPA_WRITES=%s\nGSI_WRITES=0\nQMAP_WRITES=0\nICC_WRITES=0\n' "$WIPA"
    printf 'CPU_NETWORK_WRITES=%s\nRMNET_CTL_LOG_WRITES=%s\nNETWORKPOLICY_WRITES=0\nAPPOPS_WRITES=0\nPACKAGE_WRITES=%s\n' "$WCPU" "$WCTL" "$WPKG"
    printf 'RESTORED_COUNT=%s\nROLLBACK_STATUS=%s\nENERGY_MEASURED=0\nNO_REBOOT=1\nNO_PARTITION_WRITES=1\nSELINUX=%s\n' "$REST" "$RB" "$SE"
}
publish() {
    local source stamp file serial
    source=$1; stamp=$(date +%Y%m%d_%H%M%S) || return 1; serial=0
    while [ "$serial" -lt 50 ]; do
        if [ "$serial" = 0 ]; then file=$DL/UltraMobile_X65_Ultimate_$stamp.txt
        else file=$DL/UltraMobile_X65_Ultimate_${stamp}_$serial.txt; fi
        if ! exists "$file"; then
            if ( set -C; cat "$source" > "$file" ) 2>/dev/null; then
                printf 'RELATORIO=%s\n' "$file"; return 0
            fi
            exists "$file" || break
        fi
        serial=$((serial+1))
    done
    return 1
}
early() {
    fail "$1"; summary
    # Aceita somente o relatório em armazenamento já disponível.
    if [ -d "$DL" ]; then
        local e; e=$(mktemp "$DL/.x65.XXXXXX") || exit 1
        { log "[FAILED] $1"; summary; } > "$e"
        publish "$e"; rm -f "$e"
    fi
    exit 1
}
public_device() {
    [ "$(id -u)" = 0 ] && [ "$(getprop ro.product.model)" = SM-S908E ] &&
    [ "$(getprop ro.build.PDA)" = S908EXXSEGZH4 ] &&
    [ "$(getprop ro.build.version.sdk)" = 36 ] && [ "$(uname -m)" = aarch64 ] &&
    [ "$(uname -r)" = "$KREL" ] && [ "$SE" = Enforcing ] || return 1
    case "$(getprop ro.product.device) $(getprop ro.product.vendor.device)" in
        'b0q '*|*' b0q') :;; *) return 1;; esac
    case "$(getprop ro.board.platform)" in taro|waipio) :;; *) return 1;; esac
}
self_ok() {
    local checksum
    [ -f "$0" ] && [ ! -L "$0" ] || return 1
    checksum=$(sed '/^SELF_SHA=/d' "$0" | sha256sum) || return 1
    [ "${checksum%% *}" = "$SELF_SHA" ]
}
save_engine() {
    local file
    file=$D/engine.sh
    if exists "$file"; then
        [ -f "$file" ] && [ ! -L "$file" ] || return 1
        cmp -s "$file" "$0" && return 0
    fi
    cp "$0" "$T/engine" && chmod 700 "$T/engine" && cmp -s "$0" "$T/engine" &&
        flush "$T/engine" && mv -f "$T/engine" "$file" && flush "$D"
}

extract_node() {
    base64 -d <<'X65_NODE'
f0VMRgIBAQAAAAAAAAAAAAIAtwABAAAAcAJAAAAAAABAAAAAAAAAALAAAAAAAAAAAAAAAEAAOAAC
AEAABwAGAAEAAAAFAAAAAAAAAAAAAAAAAEAAAAAAAAAAQAAAAAAArBAAAAAAAACsEAAAAAAAAAAA
AQAAAAAAAQAAAAQAAACwEAAAAAAAALAQQQAAAAAAsBBBAAAAAACoAwAAAAAAAKgDAAAAAAAAAAAB
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAQAAAAEAAAAGAAAAAAAAAHACQAAAAAAAcAIAAAAAAAA8DgAAAAAAAAAAAAAA
AAAACAAAAAAAAAAAAAAAAAAAAA0AAAABAAAAAgAAAAAAAACwEEEAAAAAALAQAAAAAAAA1wEAAAAA
AAAAAAAAAAAAAAgAAAAAAAAAAAAAAAAAAAAbAAAAAQAAAAIAAAAAAAAAiBJBAAAAAACIEgAAAAAA
ANABAAAAAAAAAAAAAAAAAAAIAAAAAAAAAAAAAAAAAAAABwAAAAEAAAADAAAAAAAAAFgUQQAAAAAA
WBQAAAAAAAAAAAAAAAAAAAAAAAAAAAAACAAAAAAAAAAAAAAAAAAAABYAAAAIAAAAAwAAAAAAAABY
FEEAAAAAAFgUAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAgAAAAAAAAAAAAAAAAAAAAlAAAAAwAAAAAA
AAAAAAAAAAAAAAAAAABYFAAAAAAAAC8AAAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAAAA4ANA
+eEjAJElAgCUqAuA0ggAoPIIAMDyCADg8gEAANQAACDU6AMAquADAarhAwKq4gMDquMDBKrkAwWq
5QMGqgEAANTAA1/W/Xuyqf0DAJHgBwqpHyAD1R8gA9UfIAPVHyAD1R8gA9UfIAPVoFNA+QAAQDkB
AIBSHwABa+AHnxpAAAA1EAAAFKBTQPmhV0D5AABAOSEAQDkfAAFr4BefGkAAADUIAAAUoFNA+QAE
AJGgUwD5oFdA+QAEAJGgVwD56///F6BTQPmhV0D5AABAOSEAQDkfAAFr4BefGr8DAJH9e86owANf
1v17sqn9AwCR4AcKqeIPC6nkFwypHyAD1R8gA9UfIAPVHyAD1R8gA9UfIAPVoFNA+aFbQPkfAAHr
4BefGkAAADUHAAAUoFdA+aFfQPkfAAHr4BefGkAAADQDAAAUAACAUgIAABQgAIBSvwMAkf17zqjA
A1/W/Xuyqf0DAJHgBwqp4g8Lqf8DBNEfIAPVHyAD1R8gA9UfIAPVHyAD1aCjQLkAfECTBgCAUgUA
gFIEAIBSAwCAUqIDBNHhAwCqgAWAUp///5cBAIBSHwAB6+CnnxpAAAA0BwAAFKADUPihV0D5HwAB
6+AHnxpAAAA1AwAAFAAAgFIgAAAUoKNAuQB8QJMGAIBSBQCAUgQAgFIDAIBSogME0eEDAKoACoBS
iP//lwEAgFIfAAHr4KefGkAAADQHAAAUoINQ+AEAgFIfAAHr4BefGkAAADUDAAAUAACAUgkAABSg
W0D5oQNQ+AEAAPmgW0D5ACAAkaGDUPgBAAD5IACAUr8DAJH9e86owANf1v17sqn9AwCR4AcKqR8g
A9UfIAPVHyAD1R8gA9UfIAPVHyAD1aCrQLkBAJDSAQGg8gAAASoAfECTBgCAUgUAgFIEAIBS4wMA
qqJTQPlhDICSAAeAUlr//5cAfGDTAPxg078DAJH9e86owANf1v17sqn9AwCR4AcKqR8gA9UfIAPV
HyAD1R8gA9UfIAPVHyAD1aCjQLkAfECTBgCAUgUAgFIEAIBSAwCAUgIAgFLhAwCqIAeAUkL//5e/
AwCR/XvOqMADX9b9e7Kp/QMAkeAHCqniDwup/4MA0R8gA9UfIAPVHyAD1R8gA9UfIAPVAQCAUqBX
QPnD//+XoEMfuAAAgFKgAx+4oENfuAEAgFIfAAFr4KefGkAAADUDAAAUAACAUkwAABSgU0D5AGAA
kaJbQPkBAED5oENfuG///5cBAIBSHwABa+AHnxpAAAA1PgAAFKBDX7gAfECTBgCAUgUAgFIEAIBS
AwGAUqIjANHhAwCq4AeAUhL//5eggx74oINe+EEAgFIfAAHr4BefGkAAADUHAAAUoJNfOEEBgFIf
AAFr4BefGkAAADQHAAAUoINe+CEAgFIfAAHr4BefGkAAADUhAAAUoINfOADAAFGgQx64oENeuAEA
gFIfAAFr4LefGkAAADUYAAAUoENeuGEAgFIfAAFr4MefGkAAADUSAAAUoFNA+QCAAJGhQ164IgCA
UkEgwRoAAEC5AAABCgEAgFIfAAFr4AefGkAAADUGAAAUoF9A+aFDXrgBAAC5IACAUqADH7igQ1+4
if//l6ADX7i/AwCR/XvOqMADX9b9e7Kp/QMAkeAHCqn/gwDRHyAD1R8gA9UfIAPVHyAD1R8gA9UA
AIBSoEMeuKBDXrjhAwCqAAQAEaBDHrghfECToGMA0QAAAYuhV0D5QgGAUj4IwprBhwKbIcAAkSEc
SNMh/FjTIfxg0wEAADmgV0D5QQGAUgAIwZqgVwD5oFdA+QEAgFIfAAHr4AefGkAAADTn//8XAACA
UqADHrigA164oUNeuB8AAWvgp58aQAAANRUAABQGAAAUoANeuOEDAKoABAARoAMeuPX//xegA164
AHxAk6FTQPkgAACLoUNeuKIDXrghAAJLIQQAUSF8QJOiYwDRQQABiyEAQDkBAAA57v//F6BDXri/
AwCR/XvOqMADX9b9e7Kp/QMAkeAHCqniDwup/0MA0R8gA9UfIAPVHyAD1R8gA9UfIAPVoVdA+aBT
QPmv//+XoMMfuKDDX7jhAwCqAAQAEaDDH7ghfECToFNA+QAAAYtBB4BSAQAAOaDDX7gAfECToVNA
+SAAAIuhW0D5n///l6HDX7ggAAALoMMfuKDDX7gAfECToVNA+SAAAIsBAIBSAQAAOb8DAJH9e86o
wANf1v17sqn9AwCR4AcKqeIPC6kfIAPVHyAD1R8gA9UfIAPVHyAD1R8gA9WgU0D5gQAAsCHMCZEA
AED5Zf7/lwEAgFIfAAFr4AefGkAAADUpAAAUoKtAuSEAgFIfAAFr4BefGkAAADUNAAAUoLNAuUEA
gFIfAAFr4BefGkAAADQbAAAUoLNAuWEAgFIfAAFr4BefGkAAADQVAAAUoKtAuUEAgFIfAAFr4Bef
GkAAADQHAAAUoKtAuWEAgFIfAAFr4BefGkAAADUHAAAUoLNAuSEAgFIfAAFr4BefGkAAADQDAAAU
AACAUgIAABQgAIBSHAAAFKCrQLkBAIBSHwABa+AXnxpAAAA1BwAAFKCzQLkhAIBSHwABa+AXnxpA
AAA0DwAAFKCrQLkhAIBSHwABa+AXnxpAAAA1BwAAFKCzQLkBAIBSHwABa+AXnxpAAAA0AwAAFAAA
gFICAAAUIACAUr8DAJH9e86owANf1v17sqn9AwCR4AcKqR8gA9UfIAPVHyAD1R8gA9UfIAPVHyAD
1aBTQPkAAEA5AQCAUh8AAWvgF58aQAAANBcAABSgU0D5AAQAkQAAQDkBAIBSHwABa+AHnxpAAAA0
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
bG9nX2x2bABpcGEtY2xvY2sAL3N5cy9rZXJuZWwvZGVidWcvaXBhL2VuYWJsZV9jbG9ja19zY2Fs
aW5nAC9kL2lwYS9lbmFibGVfY2xvY2tfc2NhbGluZwBpcGEtbmFwaQAvc3lzL2tlcm5lbC9kZWJ1
Zy9pcGEvZW5hYmxlX25hcGlfY2hhaW4AL2QvaXBhL2VuYWJsZV9uYXBpX2NoYWluAGN0bC1sb2cA
cmVhZABjaGFuZ2UAABAAAAAAAAAAAXpSAAR4HgEbDB8AJAAAABgAAAAU8P7/oAAAAABBDuABnRye
G0MO4AEEIwAAAN7dDgAAACQAAABAAAAAjPD+/3QAAAAAQQ7gAZ0cnhtDDuABBBgAAADe3Q4AAAAk
AAAAaAAAANjw/v8MAQAAAEEO4AGdHJ4bQw7gAwQ+AAAA3t0OAAAAJAAAAJAAAAC88f7/bAAAAABB
DuABnRyeG0MO4AEEFgAAAN7dDgAAACQAAAC4AAAAAPL+/1gAAAAAQQ7gAZ0cnhtDDuABBBEAAADe
3Q4AAAAkAAAA4AAAADDy/v+YAQAAAEEO4AGdHJ4bQw6AAgRhAAAA3t0OAAAAJAAAAAgBAACg8/7/
FAEAAABBDuABnRyeG0MOgAIEQAAAAN7dDgAAACQAAAAwAQAAjPT+/6QAAAAAQQ7gAZ0cnhtDDvAB
BCQAAADe3Q4AAAAkAAAAWAEAAAj1/v9oAQAAAEEO4AGdHJ4bQw7gAQRVAAAA3t0OAAAAJAAAAIAB
AABI9v7/uAAAAABBDuABnRyeG0MO4AEEKQAAAN7dDgAAACQAAACoAQAA2Pb+/6AFAAAAQQ7gAZ0c
nhtDDsADBGMBAADe3Q4AAAAAAAAAAC50ZXh0AC5kYXRhAC5kYXRhLnJvAC5ic3MALmVoX2ZyYW1l
AC5zaHN0cnRhYgA=
X65_NODE
}
extract_qmap() {
    base64 -d <<'X65_QMAP'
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
IQQA0SkFALFD//9U/0MAkcADX9YAY2xhbmcgdmVyc2lvbiAxNy4wLjAgKGh0dHBzOi8vZ2l0aHVi
LmNvbS9zd2lmdGxhbmcvbGx2bS1wcm9qZWN0LmdpdCAxMDk5OWI2ZDAzNGZlMzE4ZjNkNTZjODNi
ZGRiNjU3MjU5M2E4YmIwKQBMaW5rZXI6IExMRCAxNy4wLjAgKGh0dHBzOi8vZ2l0aHViLmNvbS9z
d2lmdGxhbmcvbGx2bS1wcm9qZWN0LmdpdCAxMDk5OWI2ZDAzNGZlMzE4ZjNkNTZjODNiZGRiNjU3
MjU5M2E4YmIwKQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAQAAAAQA8f8AAAAAAAAAAAAAAAAA
AAAADQAAAAAAAgAAAiEAAAAAAAAAAAAAAAAAEAAAAAAAAQBYASAAAAAAAAAAAAAAAAAAEwAAAAEA
AwDECiIAAAAAAAAAAQAAAAAAFwAAAAIAAgCIBCEAAAAAANQEAAAAAAAAHQAAAAIAAgDUCSEAAAAA
AGwAAAAAAAAAJgAAAAIAAgBcCSEAAAAAAHgAAAAAAAAALAAAAAIAAgBACiEAAAAAAIQAAAAAAAAA
MAAAAAAAAQBgASAAAAAAAAAAAAAAAAAAMwAAAAAAAQBwASAAAAAAAAAAAAAAAAAANgAAAAAAAwDE
CiIAAAAAAAAAAAAAAAAAOQAAAAAAAQC8ASAAAAAAAAAAAAAAAAAAPAAAAAAABAAAAAAAAAAAAAAA
AAAAAAAAPwAAABIAAgAAAiEAAAAAAAAAAAAAAAAARgAAABIAAgAIAiEAAAAAAGgCAAAAAAAATgAA
ABIAAgBwBCEAAAAAABgAAAAAAAAAAC5yb2RhdGEALnRleHQALmJzcwAuY29tbWVudAAuc3ltdGFi
AC5zaHN0cnRhYgAuc3RydGFiAABxbWFwX3JlYWQuYwAkeAAkZABidWYAcGFyc2UAc3RybWF0Y2gA
YXR0cnMAbnVtACRkACRkACRkACRkACRkAF9zdGFydABzdGFydF9jAG1lbXNldAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAEAAAABAAAAMgAAAAAAAABYASAAAAAAAFgBAAAAAAAAqAAAAAAAAAAAAAAAAAAAAAgAAAAAAAAA
AAAAAAAAAAAJAAAAAQAAAAYAAAAAAAAAAAIhAAAAAAAAAgAAAAAAAMQIAAAAAAAAAAAAAAAAAAAE
AAAAAAAAAAAAAAAAAAAADwAAAAgAAAADAAAAAAAAAMQKIgAAAAAAxAoAAAAAAAAAAAEAAAAAAAAA
AAAAAAAABAAAAAAAAAAAAAAAAAAAABQAAAABAAAAMAAAAAAAAAAAAAAAAAAAAMQKAAAAAAAA2wAA
AAAAAAAAAAAAAAAAAAEAAAAAAAAAAQAAAAAAAAAdAAAAAgAAAAAAAAAAAAAAAAAAAAAAAACgCwAA
AAAAAJgBAAAAAAAABwAAAA4AAAAIAAAAAAAAABgAAAAAAAAAJQAAAAMAAAAAAAAAAAAAAAAAAAAA
AAAAOA0AAAAAAAA3AAAAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAAC8AAAADAAAAAAAAAAAA
AAAAAAAAAAAAAG8NAAAAAAAAVQAAAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAA=
X65_QMAP
}
install_binary() {
    local name hash target
    name=$1; hash=$2; target=$D/$name
    if [ -f "$target" ] && [ ! -L "$target" ] && [ "$(digest "$target")" = "$hash" ] && [ -x "$target" ]; then return 0; fi
    exists "$target" && { [ -f "$target" ] && [ ! -L "$target" ] || return 1; }
    "extract_$name" > "$T/binary" && [ "$(digest "$T/binary")" = "$hash" ] &&
        chmod 700 "$T/binary" && mv -f "$T/binary" "$target" && [ "$(digest "$target")" = "$hash" ]
}
driver() {
    local m disk note src dsha nsha x
    m=$1
    case "$m" in
      rmnet_shs) dsha=10c41939a1f855ae19864e9463205ba8cc970c785ec9b119b6191442af9f838c; nsha=1cb5c634b8c035485af962ef09f8afaa5495c8fcfa159f8fd312ea56e60b7d0e;;
      rmnet_ctl) dsha=f95a459363b446edc4b7947fe41dd635ce2a3168f08415ea7dbf08c231ab9ca8; nsha=06f4688bc5a5b58e3ed727261a0e5c8f8fa2f27e64ab65493544be12349abc1b;;
      ipam) dsha=0dd9570852e530d43eefe038629117e714fe6687c44ea5427fa100e9ef85edf0; nsha=691b1c12891161f25436b4612f166c6686173ce41287d82ed5547121fab587bc;;
      rmnet_core) dsha=cea40c31dc03a7fd95a2f66119b4b7f64c2724bdfd5df38dac51f6762b1e25e5; nsha=dc88ebf5252cc9ddc2a6e01abf47826fb89e65f343aed4d2d9b0728328b1112c;;
      *) return 1;;
    esac
    # The file on the verified firmware and the note of the loaded instance
    # provide independent checks. Defer a write if either can't be read.
    src=$SYS/module/$m; note=$src/notes/.note.gnu.build-id
    [ "$(cat "$src/initstate" 2>/dev/null)" = live ] && [ -r "$note" ] &&
        [ "$(digest "$note" 2>/dev/null)" = "$nsha" ] || return 1
    if [ ! -f "$T/match.$m" ]; then
        disk=/vendor_dlkm/lib/modules/$m.ko
        [ -r "$disk" ] || disk=/vendor/lib/modules/$m.ko
        [ -r "$disk" ] && [ "$(digest "$disk")" = "$dsha" ] || return 1
        printf '%s\n' "$dsha" > "$T/match.$m" || return 1
    fi
}
mod_for() { case "$1" in shs-stats) echo rmnet_shs;; ctl-log) echo rmnet_ctl;; ipa-clock|ipa-napi) echo ipam;; *) return 1;; esac; }
# Detect the records/locks of the versions actually examined and direct
# references in boot hooks. Never adopt a previous project's journal.
legacy_tx() {
    local f b state
    f=$1
    exists "$f.lock" && return 0
    exists "$f" || return 1
    b=$(cat "$f/boot" 2>/dev/null) || return 0
    [ "$b" = "$BOOT" ] || return 1
    state=$(cat "$f/state" 2>/dev/null) || return 0
    case "$state" in RESTORED|BASELINE) return 1;; *) return 0;; esac
}
external_owner() {
    local key word file dir
    key=$1
    case "$key" in
        shs-stats) word=DATARMNET58b009b16b
          legacy_tx "$LOCAL/crau168-rmnet" && return 0;;
        ctl-log) word=ipc_log_lvl;;
        ipa-clock) word=enable_clock_scaling
          if exists "$ROOTADB/ultrafrost_unified/journal/ipa_scaling" || exists "$ROOTADB/ultrafrost_unified/lock" || legacy_tx "$LOCAL/crau167-ipa-clock"; then return 0; fi;;
        ipa-napi) word=enable_napi_chain;;
        gaming-hub) word=$PACKAGE
          dir=$ROOTADB/ultramobile_x65_unified
          if exists "$dir/journal/pkg.$PACKAGE" || exists "$dir/lock"; then return 0; fi
          for file in "$ROOTADB"/ultrabackground*/journal.tsv; do
              [ -f "$file" ] && grep -Fq "$PACKAGE" "$file" && return 0
          done;;
        *) return 0;;
    esac
    for file in "$ROOTADB"/service.d/*.sh "$ROOTADB"/post-fs-data.d/*.sh "$ROOTADB"/modules/*/service.sh "$ROOTADB"/modules/*/post-fs-data.sh; do
        [ -f "$file" ] || continue
        if grep -Fq "$word" "$file"; then return 0; fi
    done
    return 1
}
# Binder receives three pipes. The RC is carried out of band. Large package
# dumps stay in a private file, never in argv or in the public report.
capture() {
    local outfile rc
    outfile=$1; shift
    rm -f "$T/cmd.rc" || return 1
    : | ( timeout -k 2 10 "$@" 3>&- 9>&- 2>&1; printf '%s\n' "$?" > "$T/cmd.rc" ) | cat > "$outfile" || return 1
    IFS= read -r rc < "$T/cmd.rc" || return 1
    if [ "$rc" != 0 ] || grep -Eiq 'Failed transaction|Failure calling service|SecurityException|Permission Denial|^Exception|^Error:|^Failure|^Unknown (command|option)|^Remote exception|find service' "$outfile"; then
        if grep -Fqi 'Failed transaction' "$outfile"; then log "[BINDER] $1 rc=$rc FAILED_TRANSACTION (origem indeterminada)" >&2
        else log "[BINDER] $1 rc=$rc resposta recusada/indisponível" >&2; fi
        return 1
    fi
}
package_info() {
    local u state
    # packages.list is read only and not sufficient alone. Require a unique
    # application UID and prove system-package membership for Android user 0.
    [ -f "$PKGLIST" ] && [ ! -L "$PKGLIST" ] || return 1
    u=$(awk -v p="$PACKAGE" 'NF>=5 && $2~/^[0-9]+$/ {n[$2]++; if($1==p){id=$2;hit++}} END{if(hit==1&&id>=10000&&id<=19999&&n[id]==1) print id;else exit 1}' "$PKGLIST") || return 1
    capture "$T/system.app" cmd package list packages -s -U --user 0 "$PACKAGE" || return 1
    awk -v p="package:$PACKAGE" -v u="uid:$u" '$1==p&&$2==u&&NF==2{x++;next}NF{bad=1} END{exit !(x==1&&!bad)}' "$T/system.app" || return 1
    capture "$T/pms" dumpsys -t 7 package "$PACKAGE" || return 1
    # Scope all fields to the exact active Package and the exact user section.
    awk -v p="$PACKAGE" -v uid="$u" '
      /^Packages:$/ {active=1; next}
      /^[^ \t]/ {active=0; pkg=0; user=0}
      active && /^  Package \[/ {pkg=(index($0,"  Package [" p "] (")==1); user=0; if(pkg) blocks++; next}
      pkg && /^[ \t]*(sharedUserId|sharedUser)=/ && $0 !~ /=null[ \t]*$/ {shared=1}
      pkg && /^[ \t]*User [0-9]+:/ {
        user=($0~/^[ \t]*User 0:/); if(user){users++; for(i=1;i<=NF;i++){if($i=="installed=true")inst++; if($i~/^enabled=[0-4]$/){enabled=substr($i,9);modes++}}} next}
      pkg && user && /^[ \t]*firstInstallTime=/ {
        v=$0;sub(/^[ \t]*firstInstallTime=/,"",v)
        if(v~/^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9] [0-9][0-9]:[0-9][0-9]:[0-9][0-9]$/){gsub(/[- :]/,"",v); insTime=v; dates++}}
      END{if(blocks!=1||users!=1||inst!=1||modes!=1||dates!=1||shared)exit 1; print enabled,uid ":" insTime}' "$T/pms"
}
no_metered_exception() {
    local uid
    uid=${1%%:*}
    capture "$T/allowlist" cmd netpolicy list restrict-background-whitelist || return 1
    awk -v u="$uid" '/^Restrict background (white|allow)listed UIDs:/ {
        n++; s=$0; sub(/^[^:]*:[ \t]*/,"",s); sub(/[ \t\r]+$/,"",s)
        if(s=="none"||s=="")next
        if(s!~/^[0-9]+([ \t]+[0-9]+)*$/){bad=1;next}
        c=split(s,a,/[ \t]+/); for(i=1;i<=c;i++)if(a[i]==u)protected=1; next}
        NF {bad=1} END{exit !(n==1&&!bad&&!protected)}' "$T/allowlist"
}
observe() {
    local mod
    case "$1" in
      gaming-hub) package_info;;
      *) mod=$(mod_for "$1") && driver "$mod" && "$D/node" read "$1";;
    esac
}
change() {
    local key old new token state cmdname
    key=$1; old=$2; new=$3; token=$4
    external_owner "$key" && return 73
    if [ "$key" = gaming-hub ]; then
        state=$(observe "$key") && [ "$state" = "$old $token" ] || return 73
        if [ "$new" = 3 ]; then
            no_metered_exception "$token" || return 73
            cmdname=disable-user
        else cmdname=default-state; fi
        capture "$T/pkg-set" cmd package "$cmdname" --user 0 "$PACKAGE" || return 74
        [ "$(observe "$key")" = "$new $token" ] || return 74
    else
        driver "$(mod_for "$key")" || return 73
        "$D/node" change "$key" "$old" "$new" "$token" || return $?
    fi
    return 0
}
# All entries are data, never evaluated as code. The operation, identity and
# value transitions are validated again on recovery, including partial commits.
load_record() {
    local file key
    file=$1; key=$2
    private_file "$file" && awk 'END{exit !(NR==1)}' "$file" || return 1
    IFS='|' read -r ver rkey scope token old new extra < "$file" || return 1
    [ "$ver" = v1 ] && [ "$rkey" = "$key" ] && [ -z "$extra" ] && valid_pair "$key" "$old" "$new" || return 1
    case "$key" in
        gaming-hub) [ "$scope" = user0 ] && printf '%s\n' "$token" | grep -Eq '^1[0-9]{4}:[0-9]{14}$';;
        *) printf '%s\n' "$scope" | grep -Eq '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$' &&
           printf '%s\n' "$token" | grep -Eq '^[0-9]+:[0-9]+$';;
    esac
}
forget() {
    rm -f "$1/$2" && flush "$1"
}
restore_one() {
    local folder key ver rkey scope token old new extra observed state
    folder=$1; key=$2
    load_record "$folder/$key" "$key" || { fail "$key registro inválido, preservado"; return 1; }
    if [ "$scope" != user0 ] && [ "$scope" != "$BOOT" ]; then
        log "[EXPIRED] $key outro boot, posse encerrada sem escrita"
        forget "$folder" "$key"; return $?
    fi
    observed=$(observe "$key") || { fail "$key leitura de recuperação indisponível, registro preservado"; return 1; }
    [ "${observed#* }" = "$token" ] || { fail "$key mudou de identidade, registro preservado"; return 1; }
    state=${observed%% *}
    if [ "$state" = "$old" ]; then
        keep "$key valor original já presente"; forget "$folder" "$key"; return $?
    fi
    [ "$state" = "$new" ] || { fail "$key conflito externo, atual=$state"; return 1; }
    if ! change "$key" "$new" "$old" "$token"; then
        fail "$key reversão sem confirmação, registro preservado"; return 1
    fi
    count_write "$key"; REST=$((REST+1))
    log "[RESTORED] $key $new -> $old"
    forget "$folder" "$key"
}
restore_set() {
    local folder selection key result file name
    folder=$1; selection=$2; result=0
    private_dir "$folder" || { fail "diretório de recuperação inválido"; return 1; }
    for key in $REVERSE; do
        [ "$selection" = all ] || [ "$key" = "$selection" ] || continue
        exists "$folder/$key" || continue
        restore_one "$folder" "$key" || result=1
    done
    if [ "$selection" = all ]; then
        for file in "$folder"/* "$folder"/.[!.]* "$folder"/..?*; do
            exists "$file" || continue; name=${file##*/}
            valid_key "$name" || { fail "entrada desconhecida no diário, preservada"; result=1; }
        done
    fi
    return "$result"
}
finish_commit() {
    local key file ver rkey scope token old new extra
    private_file "$I/COMMIT" && [ "$(cat "$I/COMMIT")" = v1 ] || return 1
    for key in $KEYS; do
        file=$I/$key; exists "$file" || continue
        load_record "$file" "$key" && ! exists "$J/$key" && mv "$file" "$J/$key" || return 1
        flush "$J" && flush "$I" || return 1
    done
    for file in "$I"/* "$I"/.[!.]* "$I"/..?*; do
        exists "$file" || continue; [ "$file" = "$I/COMMIT" ] || return 1
    done
    rm "$I/COMMIT" && flush "$I" && rmdir "$I" && flush "$D"
}
recover() {
    exists "$I" || return 0
    private_dir "$I" || { fail 'área pendente inválida'; RB=PENDING; return 1; }
    if exists "$I/COMMIT"; then
        if finish_commit; then log '[RECOVERY] commit anterior concluído'; return 0; fi
        fail 'falha ao concluir commit anterior'; RB=PENDING; return 1
    fi
    log '[RECOVERY] revertendo exclusivamente as intenções da aplicação interrompida'
    if restore_set "$I" all && rmdir "$I" && flush "$D"; then RB=RECOVERED; return 0; fi
    RB=PENDING; return 1
}
# Return nonzero for errors after an intent was issued. Optional unavailable
# controls are explicit skips and do not make another subsystem unavailable.
apply_one() {
    local key observed oldstate ident target label mod rc
    local ver rkey scope token old new extra
    key=$1
    if exists "$J/$key"; then
        load_record "$J/$key" "$key" || { fail "$key registro ativo inválido"; return 1; }
        if [ "$scope" != user0 ] && [ "$scope" != "$BOOT" ]; then
            forget "$J" "$key" || return 1
            log "[EXPIRED] $key registro runtime de outro boot"
        else
            observed=$(observe "$key") || { skip "$key já tem diário, leitura atual indisponível"; return 0; }
            if [ "$observed" = "$new $token" ]; then keep "$key já aplicado por este módulo"
            else skip "$key alterado após a aplicação, diário preservado"; fi
            return 0
        fi
    fi
    if external_owner "$key"; then skip "$key pertence a outro diário ou foi encontrado em um script de inicialização"; return 0; fi
    if [ "$key" != gaming-hub ]; then
        mod=$(mod_for "$key")
        if [ "$NATIVE" != 1 ] || ! driver "$mod"; then skip "$key ELF/driver ativo, build ID ou SHA-256 indisponível/incompatível"; return 0; fi
    fi
    observed=$(observe "$key") || { skip "$key interface, identidade ou serviço indisponível"; return 0; }
    oldstate=${observed%% *}; ident=${observed#* }
    case "$key" in
        shs-stats) target=0;; ctl-log|ipa-clock|ipa-napi) target=1;; gaming-hub) target=3;;
    esac
    if [ "$oldstate" = "$target" ]; then keep "$key=$oldstate, sem assumir a posse"; return 0; fi
    if [ "$key" = shs-stats ] && [ "$(cat "$SYS/module/rmnet_shs/parameters/DATARMNET756bdd424a" 2>/dev/null)" != 0 ]; then
        skip 'shs-stats depuração SHS em uso ou não verificável'; return 0
    fi
    if ! valid_pair "$key" "$oldstate" "$target"; then skip "$key política anterior preservada ($oldstate)"; return 0; fi
    if [ "$key" = gaming-hub ]; then
        label=user0
        no_metered_exception "$ident" || { skip "$key exceção de rede ou leitura não confirmada"; return 0; }
    else label=$BOOT; fi
    if ! printf 'v1|%s|%s|%s|%s|%s\n' "$key" "$label" "$ident" "$oldstate" "$target" > "$T/record" ||
       ! flush "$T/record" || exists "$I/$key" || ! mv "$T/record" "$I/$key" || ! flush "$I" ||
       ! load_record "$I/$key" "$key"; then
        fail "$key falha ao gravar a intenção"; return 1
    fi
    change "$key" "$oldstate" "$target" "$ident"; rc=$?
    if [ "$rc" = 0 ]; then
        FORWARD=$((FORWARD+1)); count_write "$key"; log "[CONFIRMED] $key $oldstate -> $target"; return 0
    fi
    # 69/73 are explicit returns before a write. Killing the helper or an
    # ambiguous transport failure leaves the intent for comparison on recovery.
    case "$rc" in
        69|73) forget "$I" "$key" || { fail "$key falha no diário"; return 1; }
               skip "$key inacessível, dono ou valor alterado antes de escrever (rc=$rc)"; return 0;;
    esac
    fail "$key resultado indeterminado (rc=$rc)"; return 1
}
domain_report() {
    skip 'MODEM/RF/SA/NSA/RRC/DRX/BWP/CA/MIMO: sem controle local reversível qualificado no GZH4'
    skip 'RADIO_HAL/QMI: estado e notificações pertencem à telefonia e aos clientes de dados'
    skip 'IPA_DEFER: timeout compilado no ipam original, voto é do cliente'
    skip 'GSI: mudança de configuração requer o handle do anel e executa reset'
    skip 'QMAP/PS_INTERVAL: parâmetros da porta compartilhada e intervalo sem backup runtime qualificado'
    skip 'ICC/DDR/LLCC: votos agregados e pertencentes aos consumidores'
    skip 'RPS/XPS/IRQ/WALT: distribuição compartilhada, sem perfil superior demonstrado'
    log '[HISTÓRICO] Unified: 5 pacotes e 6 políticas no relatório anterior. Ações antigas fora dos contadores.'
    log '[APPS] WhatsApp, Chrome, ChatGPT, TikTok, YouTube Music, Gmail, ferramentas root, Buds, Wearable e Zepp preservados.'
    log '[APPS] Rubin, Tips, Free, Global Goals, TV Plus, Themes, PENUP, AR Zone, Members e Feedback: políticas anteriores ou uso não confirmado. DiagMonAgent: identidade compartilhada/incerta e diagnóstico.'
}
qmap_report() {
    local n ix parent seen result
    seen=' '
    if [ "$QREAD" != 1 ] || ! driver rmnet_core; then skip 'leitura QMAP/driver indisponível'; return; fi
    for n in rmnet_data0 rmnet_data1; do
        ix=$(cat "$SYS/class/net/$n/ifindex" 2>/dev/null) && parent=$(cat "$SYS/class/net/$n/iflink" 2>/dev/null) || { skip "$n ausente"; continue; }
        case "$ix:$parent" in *[!0-9:]*|:*|*:) skip "$n índices inválidos"; continue;; esac
        case "$seen" in *" $parent "*) log "[INFO] $n compartilha iflink=$parent, leitura da porta já realizada"; continue;; esac
        if result=$("$D/qmap" "$ix" "$n") && [ "$(cat "$SYS/class/net/$n/iflink" 2>/dev/null)" = "$parent" ] &&
           [ "$(cat "$SYS/class/net/$n/ifindex" 2>/dev/null)" = "$ix" ]; then
            case "$result" in "QMAP if=$n ifindex=$ix parent=$parent "*) log "$result"; seen="$seen$parent ";;
                   *) skip "$n resposta QMAP divergente";; esac
        else skip "$n sem leitura QMAP atual"; fi
    done
}
radio_declarations() {
    local f
    for f in /vendor/etc/vintf/manifest.xml /odm/etc/vintf/manifest.xml /vendor/etc/vintf/manifest/*.xml /odm/etc/vintf/manifest/*.xml; do
        [ -r "$f" ] || continue
        awk 'BEGIN{RS="</hal>"} /<name>[ \t\r\n]*android\.hardware\.radio([.]modem)?[ \t\r\n]*<\/name>/{
          sub(/^.*<hal[ >]/,""); fmt="unknown";
          if($0~/format="aidl"/)fmt="aidl"; else if($0~/format="hidl"/)fmt="hidl";
          n=($0~/<name>[ \t\r\n]*android\.hardware\.radio\.modem[ \t\r\n]*<\/name>/)?"android.hardware.radio.modem":"android.hardware.radio";
          print "RADIO_DECLARATION=" fmt " " n}' "$f"
    done | sort -u > "$T/radio"
    if [ -s "$T/radio" ]; then cat "$T/radio"; else log 'RADIO_DECLARATION=unconfirmed'; fi
    log 'RADIO_ACTIVE_ABI=unverified'
}
perform() {
    local key match
    log "UltraMobile X65 Ultimate | $(date) | $ACTION $SELECT"
    log "MODEL=SM-S908E PDA=S908EXXSEGZH4 KERNEL=$KREL NAMESPACE=$NS"
    [ -d "$DL" ] && probe=$(mktemp "$DL/.x65-preflight.XXXXXX") && rm -f "$probe" || { fail 'Download indisponível'; return 1; }
    save_engine || { fail 'cópia privada do instalador'; return 1; }
    NATIVE=0; QREAD=0
    if install_binary node "$NODE_SHA"; then
        "$D/node" >/dev/null 2>&1; [ "$?" = 64 ] && NATIVE=1
    fi
    if [ "$NATIVE" != 1 ]; then log '[UNAVAILABLE] ELF nativo sem execução na sessão root'; fi
    if install_binary qmap "$QMAP_SHA"; then QREAD=1; fi
    if ! recover; then
        if [ "$ACTION" = rollback ] && ! exists "$I/COMMIT"; then
            restore_set "$J" "$SELECT" || :
        fi
        RB=PENDING; return 1
    fi
    if [ "$ACTION" = rollback ]; then
        if restore_set "$J" "$SELECT"; then RB=COMPLETE; return 0; fi
        RB=PENDING; return 1
    fi
    domain_report; radio_declarations; qmap_report
    mkdir -m 700 "$I" && flush "$D" || { fail 'abertura da transação'; return 1; }
    for key in $KEYS; do
        if ! apply_one "$key"; then
            if recover; then RB=AUTOMATIC_COMPLETE; fi
            return 1
        fi
    done
    # Durable decision: only after every readback. A crash after publication
    # must finish the commit, never undo an already-published transaction.
    if ! printf 'v1\n' > "$T/commit" || ! flush "$T/commit" || ! mv "$T/commit" "$I/COMMIT" || ! flush "$I"; then
        fail 'falha ao publicar a decisão'; RB=PENDING; return 1
    fi
    if ! finish_commit; then fail 'finalização do diário pendente'; RB=PENDING; return 1; fi
    A=$FORWARD
    return 0
}
run_locked() {
    make_dir "$D" && make_dir "$J" && make_dir "$D/reports" || early 'diretório privado indisponível'
    if exists "$D/lock"; then private_file "$D/lock" || early 'arquivo de lock inválido'; fi
    exec 9>>"$D/lock" || early 'lock indisponível'
    flock -n 0 <&9 || early 'há outra execução ativa ou flock está indisponível'
    T=$(mktemp -d "$D/work.XXXXXX") || early 'área temporária indisponível'
    REPORT=$(mktemp "$D/reports/run.XXXXXX") || { rmdir "$T"; early 'relatório privado indisponível'; }
    trap 'rm -rf "$T"' EXIT
    BOOT=$(cat "$PROC/sys/kernel/random/boot_id") && printf '%s\n' "$BOOT" | grep -Eq '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$' || early 'identificação de boot indisponível'
    # No mutation from the signal handler. Reconcile the durable intent exactly
    # once, with the lock still held, or preserve it for the next invocation.
    trap 'interrupted' HUP INT TERM
    perform > "$REPORT" 2>&1; RC=$?
    trap - HUP INT TERM
    summary >> "$REPORT"
    cat "$REPORT"
    if ! publish "$REPORT"; then printf 'RELATORIO_PRIVADO=%s\n' "$REPORT"; RC=1; fi
    printf 'EXIT_CODE=%s\n' "$RC"
    return "$RC"
}
interrupted() {
    trap '' HUP INT TERM
    # Local redirections can still point at the report during perform().
    { log '[INTERRUPTED]'; if exists "$I"; then recover || RB=PENDING; fi; summary; } >> "$REPORT" 2>&1
    publish "$REPORT" >&3 || printf 'RELATORIO_PRIVADO=%s\n' "$REPORT" >&3
    exit 130
}
entry() {
    local marker rc inside
    inside=0
    if [ "${1:-}" = __entered ]; then
        case "${2:-}" in private_debugfs|private_debugfs_unavailable) NS=$2;; *) exit 64;; esac
        inside=1; shift 2
    fi
    ACTION=${1:-apply}; SELECT=${2:-all}
    [ "$#" -le 2 ] || early 'uso: apply ou rollback [controle]'
    case "$ACTION:$SELECT" in apply:all|rollback:all) :;; rollback:*) valid_key "$SELECT" || early 'controle de rollback inválido';; *) early 'modo inválido';; esac
    SE=$(getenforce 2>/dev/null) || SE=unknown
    public_device || early 'incompatível: requer root, SM-S908E/b0q, taro/waipio, GZH4, Android 16, kernel exato e Enforcing'
    self_ok || early 'falha de integridade do instalador'
    exec 3>&1
    if [ "$inside" = 0 ] && [ -d /sys/kernel/debug ] && command -v unshare >/dev/null 2>&1 &&
       awk '$5=="/sys/kernel/debug"{occupied=1} / - debugfs /{occupied=1} END{exit NR>0&&!occupied?0:1}' "$PROC/self/mountinfo"; then
        make_dir "$D" || early 'diretório privado indisponível'
        marker=$(mktemp -d "$D/ns.XXXXXX") || early 'área para namespace indisponível'
        # Only this newly unshared child executes mount operations. The reentry
        # mode below is an ordinary engine entry and performs no mounts of its own.
        unshare -m "$SH" -c '
            me=$(readlink /proc/self/ns/mnt) && parent=$(readlink "/proc/$1/ns/mnt") &&
                [ -n "$me" ] && [ -n "$parent" ] && [ "$parent" != "$me" ] || exit 92
            ns=private_debugfs_unavailable
            filter=$7
            private_mounts() {
                awk "$filter" /proc/self/mountinfo
            }
            if ! private_mounts; then
                if ! mount --make-rprivate / >/dev/null 2>&1; then
                    bb=/data/adb/ksu/bin/busybox
                    [ ! -x "$bb" ] || "$bb" mount --make-rprivate / >/dev/null 2>&1
                fi
            fi
            if private_mounts && mount -t debugfs -o nosuid,nodev,noexec debugfs /sys/kernel/debug >/dev/null 2>&1; then ns=private_debugfs; fi
            : > "$2/started" || exit 92
            exec "$3" "$4" __entered "$ns" "$5" "$6"
        ' x65 "$$" "$marker" "$SH" "$0" "$ACTION" "$SELECT" \
          '{for(i=7;i<=NF && $i!="-";i++) if($i~/^(shared:|master:|propagate_from:)/)bad=1} END{exit !(NR&&!bad)}'
        rc=$?
        if [ -f "$marker/started" ]; then rm -f "$marker/started"; rmdir "$marker"; return "$rc"; fi
        rmdir "$marker"; NS=existing_debugfs_unavailable
    fi
    run_locked
}
entry "$@"
exit $?
