#!/usr/bin/env bash
# FinaSU(LyraVoid/FinaSU)를 커널에 내장한다. cos-badgeall 의 "Add FinaSU" + "static manager" 이식.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
REF="${1:-}"
echo "::group::Add FinaSU"
cd "$KERNEL_PLATFORM_FOLDER"
for i in 1 2 3; do
  rm -rf KernelSU
  git clone -q "${FINASU_URL:-https://github.com/LyraVoid/FinaSU}" KernelSU && break
  [ "$i" -lt 3 ] || die "LyraVoid/FinaSU 를 받지 못했습니다"
  sleep 5
done
[ -z "$REF" ] || git -C KernelSU checkout -q --detach "$REF" || die "FinaSU 에 '$REF' 가 없습니다"
K="$KERNEL_PLATFORM_FOLDER/KernelSU/kernel"
for f in Kconfig Makefile Kbuild; do [ -f "$K/$f" ] || die "FinaSU kernel/$f 없음 (구조 변경)"; done

SHA="$(git -C KernelSU rev-parse HEAD)"
BASE="$(git -C KernelSU merge-base HEAD refs/remotes/origin/master 2>/dev/null || echo "$SHA")"
VER=$((30000 + $(git -C KernelSU rev-list --count "$BASE")))
echo "FinaSU $SHA → 버전 $VER"

# 매니저의 "커널 빌드" 표시 끝부분을 @HEAD 대신 고정 이름으로
if ! grep -q '^# CI: pin KSU_VERSION_BRANCH' "$K/Kbuild"; then
  {
    echo ''
    echo '# CI: pin KSU_VERSION_BRANCH'
    echo "KSU_VERSION_BRANCH := ${FINASU_LABEL:-leSeraphim}"
    echo 'KSU_VERSION_FULL := v$(if $(KSU_VERSION_TAG),$(KSU_VERSION_TAG),unknown)-$(KSU_VERSION_SHA)@$(KSU_VERSION_BRANCH)'
  } >> "$K/Kbuild"
fi
# include/uapi 는 kernel/ 밖을 가리키는 심볼릭 링크라 실제 폴더로 바꾼다
if [ -L "$K/include/uapi" ]; then
  real="$(readlink -f "$K/include/uapi")"; rm "$K/include/uapi"; cp -a "$real" "$K/include/uapi"
fi
chmod +x "$K"/tools/*.sh 2>/dev/null || true
sed -i \
  -e 's|^KSU_KERNEL_DIR := $(srctree)/$(src)$|KSU_KERNEL_DIR := $(patsubst %/,%,$(dir $(abspath $(lastword $(MAKEFILE_LIST)))))|' \
  -e 's|^KSU_KERNEL_DIR := $(src)$|KSU_KERNEL_DIR := $(patsubst %/,%,$(dir $(abspath $(lastword $(MAKEFILE_LIST)))))|' \
  "$K/Kbuild"

DRV="$COMMON_KERNEL_FOLDER/drivers"
rm -rf "$DRV/kernelsu"
ln -s "$(realpath --relative-to="$DRV" "$K")" "$DRV/kernelsu"
grep -q 'obj-$(CONFIG_KSU) += kernelsu/' "$DRV/Makefile" || printf '\nobj-$(CONFIG_KSU) += kernelsu/\n' >> "$DRV/Makefile"
grep -q 'source "drivers/kernelsu/Kconfig"' "$DRV/Kconfig" || sed -i '/endmenu/i source "drivers/kernelsu/Kconfig"' "$DRV/Kconfig"
setcfg KSU y require
{ echo FINASU; echo "$VER"; } >> "${ARTIFACTS_FOLDER}/${OP_MODEL}_${OP_OS_VERSION}.txt"
{ echo "KSU_COMMIT_SHA=$SHA"; echo "KSUVER=$VER"; echo "NEED_HOOKS=false"; } >> "$GITHUB_ENV"
# 순정 GKI 의 /proc/version 과 같은 빌드 계정
if [ -n "${OP_KTIMESTAMP:-}" ]; then
  { echo "BUILD_USER=kleaf"; echo "BUILD_HOST=build-host"; } >> "$GITHUB_ENV"
fi
note "FinaSU: $VER (${SHA:0:8})"
echo "::endgroup::"

# 신뢰 매니저 서명을 FinaSU 공식 APK 인증서로 고정하고 dynamic manager 를 끈다.
# 어느 단계든 실패하면 원래 상태(dynamic manager)로 둔다.
static_manager() {
  local rel url apk cert size sum
  grep -q '^config KSU_DYNAMIC_MANAGER' "$K/Kconfig" || { echo "KSU_DYNAMIC_MANAGER 옵션 없음"; return 1; }
  rel="$(curl -fsSL --retry 3 ${GH_TOKEN:+-H "Authorization: Bearer $GH_TOKEN"} https://api.github.com/repos/LyraVoid/FinaSU/releases/latest)" || return 1
  url="$(jq -r '[.assets[] | select(.name | endswith(".apk")) | .browser_download_url] as $a
    | ($a | map(select(test("arm64";"i"))) | first) // ($a | first) // empty' <<<"$rel")"
  [ -n "$url" ] || return 1
  apk="$(mktemp --suffix=.apk)"
  curl -fsSL --retry 3 -o "$apk" "$url" || return 1
  cert="$(python3 -I "$VENDOR/extract_manager_cert.py" "$apk" | head -n1)"
  [ -n "$cert" ] || return 1
  read -r size sum <<<"$cert"
  cp "$K/Kbuild" "$K/Kbuild.orig"
  if ! python3 -I "$VENDOR/finasu_trust_cert.py" "$K/Kbuild" "$size" "$sum"; then
    mv "$K/Kbuild.orig" "$K/Kbuild"; return 1
  fi
  rm -f "$K/Kbuild.orig"
  setcfg KSU_DYNAMIC_MANAGER n
}
if static_manager; then echo "✅ 매니저 서명 고정"; else warn_skip "FinaSU static manager" "dynamic manager 유지"; fi
