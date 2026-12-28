#!/usr/bin/env bash
# olddefconfig 뒤 최종 .config 확인. 넣었다고 표시한 기능이 빠졌으면 빌드를 멈춘다.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
CFG="$1"
if [ -s "$FINA_REQ" ]; then
  while IFS= read -r l; do
    grep -qx -- "$l" "$CFG" || die "$l 이(가) olddefconfig 에서 빠졌습니다"
  done < <(sort -u "$FINA_REQ")
  echo "✅ 최종 config 확인: $(sort -u "$FINA_REQ" | sed 's/^CONFIG_//; s/=y$//' | tr '\n' ' ')"
fi
if [ -s "$FINA_WANT" ]; then
  miss=""
  while IFS= read -r l; do grep -q "^${l%%=*}=" "$CFG" || miss="$miss ${l%%=*}"; done < <(sort -u "$FINA_WANT")
  [ -z "$miss" ] || echo "::warning title=빠진 config::$miss"
fi
