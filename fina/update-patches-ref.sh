#!/usr/bin/env bash
# 빌드에 쓸 WildKernels/kernel_patches 커밋을 지금의 최신으로 갱신한다.
# 원본을 합칠 때 함께 갱신해서, 패치 파일이 바뀌거나 지워져 빌드가 깨지는 것을 막는다.
set -euo pipefail
cd "$(dirname "$0")/.."
sha="$(git ls-remote https://github.com/WildKernels/kernel_patches refs/heads/main | cut -f1)"
[[ "$sha" =~ ^[0-9a-f]{40}$ ]] || { echo "kernel_patches 최신 커밋을 읽지 못했습니다"; exit 1; }
echo "$sha" > fina/kernel_patches.ref
echo "kernel_patches: $sha"
