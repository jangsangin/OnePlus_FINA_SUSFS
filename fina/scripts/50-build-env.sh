# shellcheck shell=bash
# Build Kernel 단계에서 source 한다 (make gki_defconfig 이후, olddefconfig 이전).
# _setup_env.sh 가 매니페스트 clang 을 PATH 앞에 넣을 수 있어 선택한 clang 을 다시 앞으로 둔다.
export PATH="$CLANG_BIN_PATH:$PATH"
if [ "${OP_AFDO:-false}" = "true" ]; then
  if [ -f "$COMMON_KERNEL_FOLDER/gki/aarch64/afdo/kernel.afdo" ]; then
    scripts/config --file "$OUT/.config" -e AUTOFDO_CLANG
    export CLANG_AUTOFDO_PROFILE="$COMMON_KERNEL_FOLDER/gki/aarch64/afdo/kernel.afdo"
    echo CONFIG_AUTOFDO_CLANG=y >> "${RUNNER_TEMP:-/tmp}/fina_required.txt"
    echo "AutoFDO: $CLANG_AUTOFDO_PROFILE"
  else
    echo "::warning::AutoFDO 프로파일이 소스에 없어 끄고 빌드합니다"
  fi
fi
