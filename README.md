# llm-engines

ローカル LLM の推論エンジンを、GitHub Releases のファイルを使わずソースからビルドする。
対象は RTX 3060 12GB と WSL2（x86_64）。

| ターゲット | できるもの | 対象モデル |
|---|---|---|
| `glimmer` | `strata-glimmer` | Muse Glimmer 1.5 |
| `strata` | `build/strata/strata` | Qwen3.8-Flash-Next |
| `qwen4` | `build/qwen4/strata` | Qwen4-35B-A3B |
| `nemochonk` | `strata-nemochonk` | NemoChonk Nano |
| `llama` | `llama-server` | 上記以外、切り分け用 |

## 必要なもの

- NVIDIA ドライバー 580 以降
- `git`、`g++`、`uv`、Python 3.12 以降（uv は Python 本体をダウンロードしない設定）
- PyPI（またはそのミラー）と、Strata・llama.cpp の Git リポジトリへの接続

CUDA Toolkit のインストールは不要。`uv sync` で `.venv` に入る。

PyPI のミラーを使う場合:

```bash
export UV_DEFAULT_INDEX=https://<ミラー>/simple
```

## 使い方

```bash
./setup.sh           # CUDA とソースを取得
./build.sh glimmer   # まず 1 つ試す
./build.sh all       # 全部
./check.sh           # パスと版を確認
```

- メモリ不足で落ちるときは `JOBS=2 ./build.sh ...`
- `libcuda.so` が見つからないときは `LIBCUDA=/path/to/libcuda.so`
- Strata の `./setup.sh --build` は使わない。Glimmer ではビルド済みエンジンを取りに行く

**`.venv` は消さない。** 実行時もここの CUDA ライブラリを使う。作り直したら `./setup.sh` を再実行する。
リポジトリのフォルダを移動したときは、`.venv` と `build/` を消してやり直す。

## Strata で使う

1. 既存の `strata-<model>.json` と `run-<model>.sh` をコピーする
2. JSON の `exe` と `lib_dirs` を、`./check.sh` が表示する値に変える
3. 起動スクリプトが新しい JSON を読むように変えて起動する（Strata の `setup.sh` は通さない）

Qwen4 の `exe` が `strata-q4-lite` の場合は、設定の移行が必要なので差し替えない。

### Glimmer 1.5 系のモデルを追加する

動いている設定を元に、トークナイザー、JSON、起動スクリプトをまとめて作る。
トークナイザーは GGUF から取り出すので、ダウンロードは発生しない。元の設定は変えない。

```bash
./add-glimmer.py MODEL.gguf --from /path/to/strata-<動いているもの>.json --name ora-2.5bpw
./add-glimmer.py MODEL.gguf --from /path/to/strata-<動いているもの>.json --name ora-2.5bpw-dflash \
  --draft DFLASH.gguf
```

`--ctx`、`--kv`、`--draft-k` で調整できる。使えるのは Glimmer 1.5 系の GGUF だけ。

## llama.cpp で使う

```bash
./run-llama.sh /path/to/model.gguf
CTX=65536 ./run-llama.sh /path/to/model.gguf
```

Glimmer 1.5 で DFlash を使う場合:

```bash
CTX=32768 ./run-llama.sh MODEL.gguf \
  -md DFLASH.gguf --spec-type draft-dflash --spec-draft-n-max 4 -ngld 999
```

12GB では VRAM がぎりぎりなので、`CTX` は小さい値から上げていく。

## 12GB で比べる Glimmer 1.5

すべて画像なし。同じタスクで、所要時間とテストの通過率を比べる。

1. [Ora 2.5bpw v2](https://huggingface.co/oracomputing/Muse-Glimmer-1.5-30B-Ora-GGUF)、DFlash なし（旧版と同名なので取り直す）
2. [GSQ-RCO](https://huggingface.co/ISTA-DASLab/Muse-Glimmer-1.5-30B-GSQ-RCO-GGUF) IQ2_S、DFlash なし
3. GSQ-RCO IQ2_XS、DFlash あり

IQ3 系と、IQ2_S + DFlash は 128K で VRAM からあふれる見込み。

Ora を Strata で読めるかの確認:

```bash
build/glimmer/strata-glimmer --info MODEL.gguf
build/glimmer/strata-glimmer --model MODEL.gguf \
  --ctx 131072 --kv q8_0 --ids 1,2,3 --max-tokens 16
```

## 更新

1. `versions.env` のコミットを書き換える
2. `./setup.sh && ./build.sh glimmer` を 1 台で試す
3. 動いたら commit する。戻すときは前のコミットに戻して再ビルドする

## 確認状況

| 項目 | 状況 |
|---|---|
| 5 ターゲットのビルドと `--version`（Linux aarch64） | 確認済み |
| WSL2 x86_64 でのビルド | 未確認 |
| RTX 3060 での推論 | 未確認 |
