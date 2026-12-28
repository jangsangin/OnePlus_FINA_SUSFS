#!/usr/bin/env bash
# 릴리스에 FinaSU 매니저 APK 를 첨부한다. 커널과 같은 커밋의 릴리스일 때만 (다르면 uapi 가 어긋날 수 있음).
set -euo pipefail
: "${OUT_DIR:?}" "${KSU_SHA:?}" "${GH_TOKEN:?}"
R=LyraVoid/FinaSU
tag="$(gh api "repos/$R/releases/latest" --jq .tag_name)" || { echo "::warning::FinaSU 릴리스를 읽지 못해 매니저를 첨부하지 않습니다"; exit 0; }
sha="$(gh api "repos/$R/commits/$tag" --jq .sha)" || sha=""
if [ "$sha" != "$KSU_SHA" ]; then
  echo "::warning::커널(${KSU_SHA:0:8})과 최신 릴리스 $tag(${sha:0:8})의 커밋이 달라 매니저를 첨부하지 않습니다"; exit 0
fi
name="$(gh api "repos/$R/releases/latest" --jq '[.assets[].name | select(endswith(".apk"))] | ((map(select(test("arm64";"i"))) | first) // first // "")')"
[ -n "$name" ] || { echo "::warning::$tag 에 APK 가 없습니다"; exit 0; }
tmp="$(mktemp -d)"; gh release download "$tag" -R "$R" -p "$name" --dir "$tmp"
mkdir -p "$OUT_DIR"; cp "$tmp/$name" "$OUT_DIR/FinaSU_${tag}.apk"
echo "매니저 첨부: FinaSU_${tag}.apk"
