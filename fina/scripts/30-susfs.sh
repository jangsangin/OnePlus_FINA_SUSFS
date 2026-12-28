#!/usr/bin/env bash
# FinaSU 용 SUSFS 적용. FinaSU 는 KSU 쪽 SUSFS 코드를 이미 갖고 있어서 커널 쪽 패치만 넣는다.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
echo "::group::Apply SUSFS (FinaSU)"
export KERNEL_ROOT="$KERNEL_PLATFORM_FOLDER" FINASU_KSU="$KSU_FOLDER/kernel"
bash "$VENDOR/finasu_susfs/run.sh" verify
bash "$VENDOR/apply_susfs.sh"
bash "$VENDOR/finasu_susfs/run.sh" post
cd "$KERNEL_PLATFORM_FOLDER"
if grep -q '^config KSU_HOOK_SUSFS_INLINE' "$KSU_FOLDER/kernel/Kconfig" && sh "$KSU_FOLDER/kernel/tools/check_susfs_inline.sh" common; then
  setcfg KSU_HOOK_SUSFS_INLINE y
  echo "SUSFS inline hook 사용"
else
  echo "::warning title=SUSFS inline hook::호출 지점이 없어 Tracepoint 방식으로 빌드합니다"
fi
echo CONFIG_KSU_SUSFS=y >> "$FINA_REQ"
# 원본 빌더가 SUSFS 뒤에 넣는 패치
cd "$COMMON_KERNEL_FOLDER"
P="$KERNEL_PATCHES_FOLDER/common/hide_adb_jdwp_sockets.patch"
if [ -f "$P" ] && patch -p1 --forward --dry-run -s < "$P" >/dev/null 2>&1; then
  patch -p1 --forward --no-backup-if-mismatch < "$P"
else
  warn_skip "hide_adb_jdwp_sockets" "이 트리에 맞지 않음"
fi
echo "::endgroup::"
