#!/usr/bin/env bash
# main(원본 그대로)의 새 내용을 fina 브랜치에 합친다.
#   1) GitHub 에서 main 의 "Sync fork" 를 누른다   2) git switch fina && bash fina/sync-upstream.sh
# 지운 기기 config/manifest 때문에 생기는 충돌은 자동으로 정리하고,
# 그 밖의 파일이 충돌하면 목록만 보여주고 멈춘다. push 는 하지 않는다.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
SRC="${1:-origin/main}"
[ -z "$(git status --porcelain)" ] || { echo "커밋하지 않은 변경이 있습니다. 먼저 정리하세요."; exit 1; }
python3 -c 'import yaml' 2>/dev/null || { echo "PyYAML 필요: pip install pyyaml"; exit 1; }
[ "$SRC" != origin/main ] || git fetch origin main
if git merge-base --is-ancestor "$SRC" HEAD; then echo "이미 최신입니다."; exit 0; fi
git merge --no-ff --no-commit "$SRC" >/dev/null || true

DATA=(configs manifests devices.yml .github/canary-models.txt)
git checkout "$SRC" -- "${DATA[@]}"
tmp="$(mktemp)"; git show "$SRC:devices.yml" > "$tmp"

left="$(git diff --name-only --diff-filter=U | grep -vE '^(configs/|manifests/|devices\.yml$|\.github/canary-models\.txt$)' || true)"
if [ -n "$left" ]; then
  echo "직접 고쳐야 하는 충돌:"; echo "$left" | sed 's/^/  /'
  echo "고친 뒤: python3 fina/prune.py && bash fina/update-patches-ref.sh && git add -A && git commit"
  echo "취소하려면: git merge --abort"
  exit 1
fi
python3 fina/prune.py --upstream-devices "$tmp"; rm -f "$tmp"
bash fina/update-patches-ref.sh && git add fina/kernel_patches.ref
git add -A "${DATA[@]}"
python3 scripts/generate_devices.py --check
git commit -q -m "Merge upstream main into fina"
git log --oneline -1
echo "확인 후 올리기: git push origin fina"
