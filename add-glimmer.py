#!/usr/bin/env python3
"""Glimmer 1.5 系の GGUF を、手元のファイルだけで Strata から起動できるようにする.

動いている strata-*.json を元に、トークナイザー、JSON、起動スクリプトを作る。
ダウンロードはしない。追加のパッケージも使わない。

例:
    ./add-glimmer.py ~/models/Ora-2.5bpw.gguf --from ~/Strata/strata-glimmer.json --name ora-2.5bpw
"""

import argparse
import json
import logging
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
EXE = ROOT / "build/glimmer/strata-glimmer"
# 元の JSON から引き継がない項目（元のモデル専用の値、手動設定の控え、画像機能）
DROP_KEYS = ("user_args", "args_written", "glimmer_draft", "glimmer_mmproj", "vision")

log = logging.getLogger("add-glimmer")


class SetupError(Exception):
    """利用者が直せる問題."""


def parse_args() -> argparse.Namespace:
    """コマンドライン引数を読む."""
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("model", type=Path, help="Glimmer 1.5 系の GGUF")
    p.add_argument("--from", dest="base", type=Path, required=True, help="動いている strata-*.json")
    p.add_argument("--name", required=True, help="新しい設定の名前（例: ora-2.5bpw）")
    p.add_argument("--draft", type=Path, help="DFlash の GGUF（省略すると DFlash なし）")
    p.add_argument("--draft-k", type=int, choices=(4, 7, 8, 15), help="先読みの数")
    p.add_argument("--ctx", type=int, default=131072, help="コンテキスト長（既定 131072）")
    p.add_argument("--kv", help="KV キャッシュの形式（既定: DFlash ありは q4_1、なしは q8_0）")
    p.add_argument("--run", type=Path, help="元の run-*.sh（省略すると JSON と同じフォルダから探す）")
    p.add_argument("--force", action="store_true", help="同名の JSON と起動スクリプトを上書きする")
    args = p.parse_args()
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]*", args.name):
        p.error("--name には英数字と . _ - だけを使ってください")
    if args.draft_k and not args.draft:
        p.error("--draft-k は --draft と一緒に使ってください")
    return args


def existing_file(path: Path) -> Path:
    """絶対パスにして返す。ファイルがなければ SetupError."""
    path = path.expanduser().absolute()
    if not path.is_file():
        raise SetupError(f"ファイルがありません: {path}")
    return path


def cuda_lib_dir(exe: Path) -> str | None:
    """エンジンが実際に読み込む cuBLAS のフォルダを返す."""
    out = subprocess.run(["ldd", str(exe)], capture_output=True, text=True, check=False).stdout
    found = re.search(r"libcublas\.so\S* => (/\S+)", out)
    return str(Path(found[1]).parent) if found else None


def find_run_script(base: Path) -> Path:
    """元の JSON を使っている run-*.sh を探す."""
    for script in sorted(base.parent.glob("run-*.sh")):
        if str(base) in script.read_text(encoding="utf-8"):
            return script
    raise SetupError(f"{base} を使う run-*.sh が見つかりません。--run で指定してください")


def export_tokenizer(model: Path, dst: Path, lib_dirs: list[str]) -> None:
    """GGUF に入っているトークナイザーと会話の書式を取り出す."""
    env = os.environ | {"LD_LIBRARY_PATH": ":".join([*lib_dirs, os.environ.get("LD_LIBRARY_PATH", "")]).strip(":")}
    done = subprocess.run(
        [str(EXE), "--export-tokenizer", str(model), str(dst)], capture_output=True, text=True, env=env, check=False
    )
    if done.returncode or not (dst / "vocab.json").is_file():
        raise SetupError(f"トークナイザーを取り出せません:\n{done.stdout}{done.stderr}".rstrip())


def engine_args(args: argparse.Namespace, model: Path, draft: Path | None) -> list[str]:
    """エンジンに渡す引数を作る."""
    kv = args.kv or ("q4_1" if draft else "q8_0")
    out = ["--model", str(model), "--ctx", str(args.ctx), "--parallel", "1", "--kv", kv]
    if draft:
        out += ["--draft", str(draft)]
    if args.draft_k:
        out += ["--draft-k", str(args.draft_k)]
    return out


def main() -> None:
    """トークナイザー、JSON、起動スクリプトを作る."""
    args = parse_args()
    model, base = existing_file(args.model), existing_file(args.base)
    draft = existing_file(args.draft) if args.draft else None
    if not EXE.is_file():
        raise SetupError("エンジンがありません。先に ./build.sh glimmer を実行してください")

    config = json.loads(base.read_text(encoding="utf-8-sig"))
    if config.get("arch") != "muse-glimmer":
        raise SetupError(f"Glimmer の設定ではありません: {base}（arch={config.get('arch')}）")
    run = existing_file(args.run) if args.run else find_run_script(base)
    run_text = run.read_text(encoding="utf-8")
    if str(base) not in run_text:
        raise SetupError(f"{run} は {base} を使っていません")

    name = f"glimmer-{args.name}"
    new_json, new_run = base.parent / f"strata-{name}.json", base.parent / f"run-{name}.sh"
    for path in (new_json, new_run):
        if path in (base, run):
            raise SetupError("元の設定と同じ名前です。--name を変えてください")
        if path.exists() and not args.force:
            raise SetupError(f"すでにあります: {path}（上書きするなら --force）")

    lib_dir = cuda_lib_dir(EXE)
    lib_dirs = [lib_dir] if lib_dir else config.get("lib_dirs") or []
    # モデルごとに分ける。DFlash の有無だけが違う設定では使い回す
    tokenizer = base.parent / "tokenizers" / model.stem
    export_tokenizer(model, tokenizer, lib_dirs)

    for key in DROP_KEYS:
        config.pop(key, None)
    config |= {
        "exe": str(EXE),
        "args": engine_args(args, model, draft),
        "tokenizer": str(tokenizer),
        "model_name": name,
        "log": str(base.parent / f"strata-{name}.log"),
        "lib_dirs": lib_dirs,
    }
    if draft:
        config["glimmer_draft"] = str(draft)
    new_json.write_text(json.dumps(config, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    new_json.chmod(base.stat().st_mode & 0o777)  # api_key が入っていることがあるので権限も合わせる
    new_run.write_text(run_text.replace(str(base), str(new_json)), encoding="utf-8")
    new_run.chmod(0o755)

    log.info("トークナイザー: %s", tokenizer)
    log.info("設定:           %s", new_json)
    log.info("ログ:           %s", config["log"])
    log.info("DFlash:         %s", "あり" if draft else "なし")
    log.info("pi の id:       %s", name)
    log.info("\n動いているサーバーを止めてから起動:\n  %s", new_run)


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO, format="%(message)s", stream=sys.stdout)
    try:
        main()
    except (SetupError, OSError, ValueError) as e:
        sys.exit(f"エラー: {e}")
