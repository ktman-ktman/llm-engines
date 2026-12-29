#!/usr/bin/env bash
# 使い方: ./run-llama.sh MODEL.gguf [llama-server の追加オプション...]
#   CTX=65536 PORT=8080 で変更できる
set -euo pipefail
[ $# -gt 0 ] || { sed -n '2,3s/^# \{0,1\}//p' "$0"; exit 1; }
model=$(realpath "$1"); shift
source "$(dirname "${BASH_SOURCE[0]}")/scripts/common.sh"

T=$(cuda_root)
export LD_LIBRARY_PATH="$T/lib:/usr/lib/wsl/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
exec build/llama/bin/llama-server -m "$model" \
  -ngl 999 -fa on -c "${CTX:-131072}" -np 1 -ctk q8_0 -ctv q8_0 \
  --temp 1.0 --top-p 0.95 --top-k 64 --jinja --port "${PORT:-8080}" "$@"
