# shellcheck shell=bash
# fina/scripts/*.sh 공통 함수. 빌드 액션이 GITHUB_ENV 로 넘긴 경로를 사용한다.
FINA_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VENDOR="$FINA_DIR/vendor"
FINA_REQ="${RUNNER_TEMP:-/tmp}/fina_required.txt"   # olddefconfig 뒤에도 반드시 남아야 하는 심볼
FINA_WANT="${RUNNER_TEMP:-/tmp}/fina_wanted.txt"    # 빠지면 경고만 하는 심볼
DEFCONFIG="${COMMON_KERNEL_FOLDER:-}/arch/arm64/configs/gki_defconfig"

on() { [ "${!1:-false}" = "true" ]; }
note() { echo "$*"; echo "- $*" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"; }
warn_skip() { echo "::warning title=$1 건너뜀::$2"; echo "- $1: ⚠️ 건너뜀 ($2)" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"; }
die() { echo "::error::$*"; exit 1; }

# setcfg SYM VAL [require|want]
setcfg() {
  sed -i -E "/^(# )?CONFIG_$1( is not set|=.*)$/d" "$DEFCONFIG"
  echo "CONFIG_$1=$2" >> "$DEFCONFIG"
  case "${3:-}" in
    require) echo "CONFIG_$1=$2" >> "$FINA_REQ" ;;
    want)    echo "CONFIG_$1=$2" >> "$FINA_WANT" ;;
  esac
}

# fetch_ref URL REF DIR : 얕은 받기, 3회 재시도
fetch_ref() {
  local i
  rm -rf "$3"; git init -q "$3"
  for i in 1 2 3; do
    if git -C "$3" fetch -q --depth=1 "$1" "$2"; then
      git -C "$3" checkout -q --detach FETCH_HEAD && return 0
    fi
    sleep $((i * 4))
  done
  return 1
}
