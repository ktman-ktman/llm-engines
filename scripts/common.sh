# 各スクリプトから source する共通設定
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$ROOT"
source versions.env

die() { echo "エラー: $*" >&2; exit 1; }

# pip 版 CUDA の場所
cuda_root() {
  local site
  site=$(.venv/bin/python -c 'import site; print(site.getsitepackages()[0])' 2>/dev/null) \
    || die ".venv がありません。先に ./setup.sh を実行してください"
  echo "$site/nvidia/cu13"
}

# ドライバーの libcuda.so（WSL は /usr/lib/wsl/lib）。LIBCUDA で上書きできる
find_libcuda() {
  local f
  for f in "${LIBCUDA:-}" /usr/lib/wsl/lib/libcuda.so \
           /usr/lib/x86_64-linux-gnu/libcuda.so /usr/lib/x86_64-linux-gnu/libcuda.so.1; do
    [ -n "$f" ] && [ -e "$f" ] && { echo "$f"; return; }
  done
  die "libcuda.so が見つかりません。LIBCUDA=/path/to/libcuda.so を指定してください"
}
