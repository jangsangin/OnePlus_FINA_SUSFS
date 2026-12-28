#!/usr/bin/env bash
# 매니페스트에 없는 clang 을 따로 받는다 (config 의 fina_clang).
# googlesource 는 전송이 중간에 끊겨도 curl 이 성공으로 끝날 수 있어 gzip -t 로 검사하고,
# 실패하면 다른 clang 으로 조용히 넘어가지 않고 빌드를 멈춘다.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
url="${OP_FINA_CLANG:-}"
[ -n "$url" ] || { echo "fina_clang 비어 있음: 매니페스트 clang 사용"; exit 0; }
dst="$CONFIG_FOLDER/compiler/fina"; tar="$CONFIG_FOLDER/fina-clang.tar.gz"
ok=0
for i in 1 2 3 4 5; do
  rm -f "$tar"
  if curl -fL --retry 3 --retry-delay 5 --connect-timeout 60 --speed-limit 102400 --speed-time 60 -o "$tar" "$url" \
     && gzip -t "$tar"; then ok=1; break; fi
  echo "clang 다운로드 실패 또는 손상 ($i/5)"; sleep $((i * 10))
done
[ "$ok" = 1 ] || die "clang 을 받지 못했습니다: $url"
rm -rf "$dst"; mkdir -p "$dst"
tar -xzf "$tar" -C "$dst"; rm -f "$tar"
[ -x "$dst/bin/clang" ] || die "압축 안에 bin/clang 이 없습니다: $url"
{ echo "OP_ZYC_COMPILER="; echo "OP_C_COMPILER=compiler/fina/bin"; } >> "$GITHUB_ENV"
note "Clang: $("$dst/bin/clang" --version | head -n1)"
