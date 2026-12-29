#!/usr/bin/env bash
# CUDA とビルド道具を .venv に入れ、固定した版のソースを src/ に取得する
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/scripts/common.sh"

for c in uv git g++; do command -v "$c" >/dev/null || die "$c が必要です"; done

uv sync

# pip 版 CUDA に足りないリンクを補う（.venv を作り直したら再実行が必要）
T=$(cuda_root)
ln -sfn lib "$T/lib64"
for l in cudart cublas cublasLt; do ln -sfn "lib$l.so.13" "$T/lib/lib$l.so"; done

fetch() {  # fetch 名前 URL コミット
  local dir=src/$1
  [ -d "$dir/.git" ] || git init -q "$dir"
  if [ "$(git -C "$dir" rev-parse -q --verify HEAD || true)" != "$3" ]; then
    git -C "$dir" fetch -q --depth 1 "$2" "$3"
    git -C "$dir" checkout -q --detach FETCH_HEAD
  fi
  echo "$1: $(git -C "$dir" rev-parse --short HEAD)"
}
fetch Strata "$STRATA_URL" "$STRATA_COMMIT"
fetch llama.cpp "$LLAMA_CPP_URL" "$LLAMA_CPP_COMMIT"
echo "準備完了。次は ./build.sh glimmer"
