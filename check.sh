#!/usr/bin/env bash
# ビルド済みエンジンのパスと版を表示する
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/scripts/common.sh"

T=$(cuda_root)
export LD_LIBRARY_PATH="$T/lib:/usr/lib/wsl/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
status=0
for exe in build/glimmer/strata-glimmer build/strata/strata build/qwen4/strata \
           build/nemochonk/strata-nemochonk build/llama/bin/llama-server; do
  if [ ! -x "$exe" ]; then echo "[未ビルド] $exe"; continue; fi
  if out=$("./$exe" --version 2>&1); then
    echo "[OK] $ROOT/$exe  ($(grep -m1 -E 'strata|version' <<<"$out"))"
  else
    echo "[NG] $ROOT/$exe"; tail -n 3 <<<"$out"; status=1
  fi
done
echo "Strata の JSON に書く lib_dirs: [\"$T/lib\"]"
exit $status
