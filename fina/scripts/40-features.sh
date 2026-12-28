#!/usr/bin/env bash
# cos-badgeall 에만 있던 기능. 기기 config(json)의 키가 true 일 때만 넣는다.
# bore / fina_bbr3 / fgetpriority 는 실패하면 빌드를 멈추고, 나머지는 맞지 않으면 경고 후 건너뛴다.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
: "${KERNEL_VER:?}" "${COMMON_KERNEL_FOLDER:?}"
FAMILY="${ANDROID_VER}-${KERNEL_VER}"
TMP="${RUNNER_TEMP:-/tmp}"
AUDIT="${DEBUG_ARTIFACTS_FOLDER:-$TMP}"
echo "### FINA 추가 기능" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"

BP="$TMP/bouteille_patches"
bouteille() { # BORE / BBRv3 패치 묶음은 필요할 때 한 번만 받는다
  [ -d "$BP/experimental" ] && return 0
  fetch_ref https://github.com/Bouteillepleine/kernel_patches "${FINA_PATCHES_REF:-refs/heads/main}" "$BP" \
    || die "Bouteillepleine/kernel_patches 를 받지 못했습니다"
}

bbr3() {
  bouteille; cd "$COMMON_KERNEL_FOLDER"
  local d="$BP/common/bbrv3" p
  local list=("$d/0001-net-tcp-backport-BBRv3-to-$FAMILY.patch"
              "$d/0002-net-tcp-bbr3-add-debugfs-diagnostics-and-runtime-tunables.patch"
              "$d/0003-net-tcp-bbr3-own-the-private-ctx-per-socket-6.12.patch")
  [ "$FAMILY" = android16-6.12 ] || { warn_skip BBRv3 "$FAMILY 패치 없음"; return 0; }
  for p in "${list[@]}"; do
    [ -f "$p" ] || die "BBRv3 패치 없음: $(basename "$p")"
    patch -p1 --no-backup-if-mismatch < "$p" || die "BBRv3 패치 실패: $(basename "$p")"
  done
  setcfg TCP_CONG_ADVANCED y; setcfg TCP_CONG_BBR3 y require
  note "BBRv3 (소켓별 ctx 소유권 수정 포함)"
}

fgetpriority() {
  cd "$COMMON_KERNEL_FOLDER"
  local up="$TMP/fgetpriority" src="$VENDOR/fgetpriority" dst=drivers/fgetpriority
  if fetch_ref https://github.com/aerath-stuff/fgetpriority "${FGETPRIORITY_COMMIT:-HEAD}" "$up" \
     && [ -f "$up/kernel/main.c" ] && [ -f "$up/kernel/Kconfig" ] && [ -f "$up/kernel/Makefile" ]; then
    src="$up/kernel"; note "fgetpriority: 업스트림 $(git -C "$up" rev-parse --short HEAD)"
  else
    note "fgetpriority: 저장소 복사본 사용"
  fi
  rm -rf "$dst"; mkdir -p "$dst"; cp -a "$src/." "$dst/"
  rm -rf "$dst/build_ddk.sh" "$dst/Makefile.ddk"
  sed -i '/default m/d' "$dst/Kconfig"
  grep -q 'config FGETPRIORITY' "$dst/Kconfig" || die "fgetpriority Kconfig 구조가 바뀌었습니다"
  python3 -I - <<'PY'
p = "drivers/Kconfig"
s = open(p).read()
if "drivers/fgetpriority/Kconfig" not in s:
    i = s.rstrip().rfind("endmenu")
    assert i != -1, "drivers/Kconfig: endmenu 없음"
    open(p, "w").write(s[:i] + 'source "drivers/fgetpriority/Kconfig"\n\n' + s[i:])
PY
  grep -q fgetpriority drivers/Makefile || printf '\nobj-$(CONFIG_FGETPRIORITY)\t+= fgetpriority/\n' >> drivers/Makefile
  setcfg FGETPRIORITY y require
}

net_extra() {
  local s
  # 순정 GKI 6.12 와 원본 빌더에 없는 것만. CIFS=y 는 netfs 내장이 필요하다.
  for s in NET_ACT_CONNMARK TCP_CONG_BIC TCP_CONG_WESTWOOD TCP_CONG_HTCP NETFS_SUPPORT CIFS CIFS_XATTR CIFS_POSIX; do
    setcfg "$s" y want
  done
  python3 -I "$VENDOR/krilikd/cifs_modules_fix.py" "$COMMON_KERNEL_FOLDER" fs/netfs/netfs.ko || true
  note "네트워크 확장: CONNMARK, CIFS, BIC/Westwood/HTCP"
}

awl() {
  if python3 -I "$VENDOR/krilikd/asb_wakeup_blocker_apply.py" --workspace "$GITHUB_WORKSPACE" \
       --tree "$COMMON_KERNEL_FOLDER" --family "$FAMILY" --patch-root "$VENDOR/patches" \
       --output "$AUDIT/asb-wakeup-blocker.json" --log "$AUDIT/asb-wakeup-blocker.log"; then
    setcfg ASB_WAKEUP_BLOCKER y require
    note "ASB wakeup blocker: /sys/kernel/asb_wakeup/blocklist (기본 비어 있음)"
  else
    warn_skip "ASB wakeup blocker" "이 서브레벨용 패치 없음"
  fi
}

rekernel() {
  local src="$TMP/rekernel" dst="$COMMON_KERNEL_FOLDER/drivers/rekernel" f
  fetch_ref https://github.com/Sakion-Team/Re-Kernel "${OP_REKERNEL_COMMIT:-ac08296174d7fb2801c0eee1084f067a34f8a0fe}" "$src" \
    || { warn_skip Re-Kernel "소스를 받지 못함"; return 0; }
  for f in Kconfig Makefile rekernel_main.c rekernel_netlink.c rekernel_binder.c rekernel_signal.c rekernel_netfilter.c rekernel_internal.h rekernel.h; do
    [ -f "$src/LKM-Source/$f" ] || { warn_skip Re-Kernel "LKM-Source/$f 없음"; return 0; }
  done
  [ ! -e "$dst" ] || { warn_skip Re-Kernel "drivers/rekernel 이 이미 있음"; return 0; }
  if ! python3 -I "$VENDOR/rekernel_builtin.py" "$COMMON_KERNEL_FOLDER" "$src/LKM-Source" "$src/LICENSE"; then
    rm -rf "$dst"; warn_skip Re-Kernel "연결 지점이 맞지 않음"; return 0
  fi
  setcfg REKERNEL y require; setcfg REKERNEL_NETWORK y require; setcfg REKERNEL_LEGACY_NETLINK n
  note "Re-Kernel 내장: $(git -C "$src" rev-parse --short=12 HEAD)"
}

usb_arsenal() {
  local src="$TMP/usb-arsenal" p a=0 b=0 c=""
  [ "$KERNEL_VER" = 6.12 ] || { warn_skip "USB Arsenal" "$KERNEL_VER 패치 없음"; return 0; }
  fetch_ref https://github.com/ravindu644/USB-Arsenal "${OP_USB_ARSENAL_COMMIT:-refs/heads/main}" "$src" \
    || { warn_skip "USB Arsenal" "소스를 받지 못함"; return 0; }
  cd "$COMMON_KERNEL_FOLDER"
  for p in "$src/kernel-patches/$KERNEL_VER"/*.patch; do
    [ -f "$p" ] || continue
    if patch -p1 --forward --dry-run -f < "$p" >/dev/null 2>&1; then
      patch -p1 --forward --no-backup-if-mismatch -f < "$p" >/dev/null; a=$((a+1))
    elif python3 -I "$VENDOR/krilikd/usb_arsenal_already_present.py" "$p"; then b=$((b+1))
    else c="$c $(basename "$p")"; fi
  done
  [ -z "$c" ] || warn_skip "USB Arsenal 일부" "$c"
  note "USB Arsenal: 적용 $a, 이미 있음 $b"
}

vpnhide() {
  # SUSFS 등 fs/ net/ 을 고치는 패치가 모두 끝난 뒤에 실행해야 한다
  local want="${OP_VPNHIDE_COMMIT:-}" src="$TMP/vpnhide" out="$AUDIT/vpnhide-review" res mode
  if [ -z "$want" ]; then
    want="$(git ls-remote --tags --refs https://github.com/okhsunrog/vpnhide 'v*' \
      | sed 's#.*refs/tags/##' | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | sort -V | tail -n1 || true)"
    [ -n "$want" ] || { warn_skip "VPN Hide" "릴리스 태그를 찾지 못함"; return 0; }
    want="refs/tags/$want"
  fi
  fetch_ref https://github.com/okhsunrog/vpnhide "$want" "$src" || { warn_skip "VPN Hide" "$want 를 받지 못함"; return 0; }
  python3 -I -c 'import sys; sys.exit(sys.version_info < (3, 12))' || { warn_skip "VPN Hide" "Python 3.12 이상 필요"; return 0; }
  rm -rf "$out"; mkdir -p "$out"
  res="$(python3 -I "$VENDOR/krilikd/vpnhide_integrate.py" --vpnhide "$src" --kernel "$COMMON_KERNEL_FOLDER" \
    --kmi "$FAMILY" --output "$out")" || { warn_skip "VPN Hide" "이 트리에 맞지 않음"; return 0; }
  mode="$(sed -n 's/^RESULT=//p' <<<"$res" | tail -n1)"
  setcfg VPNHIDE y require
  case "$mode" in
    full)     setcfg VPNHIDE_FS_HIDING y require ;;
    net-only) setcfg VPNHIDE_FS_HIDING n; echo "::warning::vpnhide: SUSFS 와 fs/ 지점이 겹쳐 네트워크 숨김만 적용" ;;
    *) die "vpnhide 결과를 알 수 없음: '${mode:-없음}'" ;;
  esac
  note "VPN Hide $(cat "$src/VERSION" 2>/dev/null || echo "$want") 내장 ($mode), vpnhide-kmod 는 설치하지 말 것"
}

exec_gate() {
  # 원본의 USB-ADB gate 는 drivers/misc/Kconfig 의 endmenu 뒤에 source 줄을 붙인다.
  # exec gate 는 endmenu 가 파일 끝이어야 하므로, 뒤에 붙은 source 줄만 메뉴 안으로 옮긴다.
  python3 -I - "$COMMON_KERNEL_FOLDER/drivers/misc/Kconfig" <<'PY'
import sys
p = sys.argv[1]
head, sep, tail = open(p).read().rpartition("\nendmenu\n")
extra = [ln for ln in tail.splitlines() if ln.strip()]
if sep and extra and all(ln.startswith('source "') for ln in extra):
    open(p, "w").write(head + "\n" + "\n".join(extra) + "\nendmenu\n")
PY
  if python3 -I "$VENDOR/krilikd/krilikd_exec_gate_apply.py" --tree "$COMMON_KERNEL_FOLDER" --family "$FAMILY" \
       --source "$VENDOR/exec_gate/krilikd_exec_gate.c" --output "$AUDIT/krilikd-exec-gate.json"; then
    setcfg KRILIKD_EXEC_GATE y require
    note "exec gate: /dev/krilikd_exec_gate (모니터가 켜기 전까지 대기)"
  else
    warn_skip "exec gate" "이 트리에 맞지 않음"
  fi
}

bore() {
  bouteille; cd "$COMMON_KERNEL_FOLDER"
  local p="$BP/experimental/bore_${KERNEL_VER}.patch" core=kernel/sched/core.c n
  [ "$KERNEL_VER" = 6.12 ] || { warn_skip BORE "$KERNEL_VER 는 시험하지 않음"; return 0; }
  [ -f "$p" ] || die "BORE 패치 없음: $p"
  if ! grep -q CONFIG_SCHED_BORE kernel/sched/sched.h; then
    sed -i 's/750000ULL/700000ULL/g; s/0\.75 msec/0.70 msec/g' kernel/sched/fair.c
    patch -p1 --ignore-whitespace --no-backup-if-mismatch -F3 < "$p" || die "BORE 패치 실패"
    # 아래 두 곳은 패치가 아니라 이름으로 찾아 넣는다 (주변 문맥이 트리마다 다름)
    sed -i -E 's/^([[:space:]]*)u64 slice = normalized_sysctl_sched_base_slice;/\1u64 slice = sysctl_sched_base_slice;/' kernel/sched/fair.c
    if ! grep -q 'sched_bore_init();' "$core"; then
      n=$(grep -c '^[[:space:]]*wait_bit_init();' "$core" || true)
      [ "$n" = 1 ] || die "core.c 의 wait_bit_init() 이 $n 개라 BORE 초기화를 넣을 수 없음"
      sed -i 's/^\([[:space:]]*\)wait_bit_init();/#ifdef CONFIG_SCHED_BORE\n\1sched_bore_init();\n#endif\n\n&/' "$core"
    fi
  fi
  setcfg SCHED_BORE y require
  note "BORE 스케줄러: 부팅부터 켜짐 (/proc/sys/kernel/sched_bore)"
}

sultan_rcu_kernfs() {
  # 원본 opt 묶음의 Sultan 패치 중 RCU / kernfs 만. fair 는 BORE 와 겹치고 schedutil 은 6.12.69 에 맞지 않는다.
  on OP_OPT && { echo "opt 묶음에서 이미 적용됨"; return 0; }
  cd "$COMMON_KERNEL_FOLDER"
  local n p
  for n in rcu_unbound kernfs_stackbuf; do
    p="$KERNEL_PATCHES_FOLDER/common/${n}_${KERNEL_VER}.patch"
    if [ -f "$p" ] && patch -p1 --forward --dry-run -s -f < "$p" >/dev/null 2>&1; then
      patch -p1 --forward --no-backup-if-mismatch -f < "$p"
      note "Sultan $n"
    else
      warn_skip "Sultan $n" "이 트리에 맞지 않음"
    fi
  done
}

lsm_count() {
  # 커널은 켜진 LSM 개수만큼만 자리를 만든다. BBG 가 이 목록에 없어 한 자리가 모자라고,
  # 맨 뒤의 bpf LSM 이 밀려나 초기화되지 않는다 ("builtin: out of LSM static calls!?").
  local h="$COMMON_KERNEL_FOLDER/include/linux/lsm_count.h"
  [ -f "$h" ] || { echo "lsm_count.h 없음: 필요 없음"; return 0; }
  grep -q CONFIG_BBG "$h" && { echo "이미 반영됨"; return 0; }
  python3 -I - "$h" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
a = "/*\n *  There is a trailing comma"
b = "#define MAX_LSM_COUNT\t\t\t\\\n\tCOUNT_LSMS(\t\t\t\\\n"
assert s.count(a) == 1 and s.count(b) == 1, "lsm_count.h 구조가 바뀌었습니다"
s = s.replace(a, "#if IS_ENABLED(CONFIG_BBG)\n#define BBG_ENABLED 1,\n#else\n#define BBG_ENABLED\n#endif\n\n" + a)
s = s.replace(b, b + "\t\tBBG_ENABLED\t\t\\\n")
open(p, "w").write(s)
PY
  note "LSM 개수에 BBG 반영 (bpf LSM 누락 수정)"
}

run() { on "$1" || return 0; echo "::group::[FINA] $2"; ( "$2" ); echo "::endgroup::"; }
run OP_BBG          lsm_count
run OP_SULTAN_RCU_KERNFS sultan_rcu_kernfs
run OP_FINA_BBR3    bbr3
run OP_FGETPRIORITY fgetpriority
run OP_NET_EXTRA    net_extra
run OP_AWL          awl
run OP_REKERNEL     rekernel
run OP_USB_ARSENAL  usb_arsenal
run OP_VPNHIDE      vpnhide
run OP_EXEC_GATE    exec_gate
run OP_BORE         bore

rej="$(find "$COMMON_KERNEL_FOLDER" -name '*.rej' -print -quit)"
[ -z "$rej" ] || die "적용되지 않은 패치 조각이 남아 있음: $rej"
