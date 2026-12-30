#!/usr/bin/env bash
# 使い方: ./build.sh glimmer|strata|qwen4|nemochonk|llama|all ...
#   JOBS=2      並列数（既定 4。メモリ不足で落ちるときは下げる）
#   CUDA_ARCH=86  GPU の世代（既定 86 = RTX 30 シリーズ）
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/scripts/common.sh"

[ $# -gt 0 ] || { sed -n '2,4s/^# \{0,1\}//p' "$0"; exit 1; }
[ "$1" = all ] && set -- glimmer strata qwen4 nemochonk llama

T=$(cuda_root)
[ -e "$T/lib64" ] || die "CUDA のリンクがありません。./setup.sh を実行してください"
export PATH="$ROOT/.venv/bin:$PATH"

build() {  # build 名前 ソース ターゲット [cmake の追加オプション...]
  local name=$1 src=$2 target=$3; shift 3
  [ -d "$src" ] || die "$src がありません。先に ./setup.sh を実行してください"
  echo "== $name"
  cmake -S "$src" -B "build/$name" -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_CUDA_ARCHITECTURES="${CUDA_ARCH:-86}" \
    -DCMAKE_CUDA_COMPILER="$T/bin/nvcc" -DCUDAToolkit_ROOT="$T" "$@"
  cmake --build "build/$name" --target "$target" -j "${JOBS:-4}"
}

for t in "$@"; do
  case $t in
    glimmer)   build glimmer src/Strata/engine/src/glimmer strata-glimmer ;;
    strata)    build strata src/Strata/engine strata \
                 -DSTRATA_ENABLE_CUDA=ON -DSTRATA_BUILD_TESTS=OFF ;;
    # 同じソースを Qwen4-35B-A3B の形でコンパイルする（上の strata では動かない）
    qwen4)     build qwen4 src/Strata/engine strata \
                 -DSTRATA_ENABLE_CUDA=ON -DSTRATA_BUILD_TESTS=OFF \
                 -DSTRATA_GEOMETRY=q4_lite -DSTRATA_WINDOW_MAX_T=128 ;;
    # GSQ-RCO の GGUF と .strata は ncx で動く。Strata の配布版と同じく strata-nemochonk の名前で置く
    nemochonk) build nemochonk src/Strata/engine/src/nemochonk ncx
               cp -f build/nemochonk/ncx build/nemochonk/strata-nemochonk ;;
    llama)     libcuda=$(find_libcuda)
               build llama src/llama.cpp llama-server \
                 -DGGML_CUDA=ON -DLLAMA_USE_PREBUILT_UI=OFF \
                 -DCUDA_cuda_driver_LIBRARY="$libcuda" \
                 -DCMAKE_EXE_LINKER_FLAGS="-Wl,-rpath-link,$T/lib" ;;
    *) die "不明なターゲット: $t" ;;
  esac
done
./check.sh
