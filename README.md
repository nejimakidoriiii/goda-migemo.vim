# goda-migemo.vim

Neovim 0.12 以降の `/`・`?` で、Enter 確定時にローマ字の検索語を Migemo 変換します。入力中は Neovim 標準の `incsearch` がそのまま働きます。

## セットアップ

Neovim の `runtimepath` に本プラグインと [goda.vim](https://github.com/Shougo/goda.vim) を追加してください。Go 1.26 以降が必要です。goda.vim のテスト済みリビジョンは `4716a935a3530bc297c60ebc62408a1d922d2579` です。

[yet-another-migemo-dict](https://github.com/oguna/yet-another-migemo-dict) の手順で UTF-8 の `migemo-dict` を用意してください。本プラグインのリポジトリルートから次を実行します。`/path/to/migemo-dict` は用意した辞書の場所に置き換えてください。

```sh
data_dir="${XDG_DATA_HOME:-$HOME/.local/share}/${NVIM_APPNAME:-nvim}/goda-migemo"
mkdir -p "$data_dir"
go build -o "$data_dir/goda-migemo" ./cmd/goda-migemo
"$data_dir/goda-migemo" compact /path/to/migemo-dict "$data_dir/migemo.compact"
export GODA_MIGEMO_DICT="$data_dir/migemo.compact"
```

辞書パスは Neovim を起動する環境に設定します。別の場所にビルドした場合は、最初の変換前に `vim.g.goda_migemo_bin` にバイナリの絶対パスを指定してください。Go プロセスは最初の変換で遅延起動し、起動時にローカル辞書を読みます。変換には [gomigemo](https://github.com/oguna/gomigemo) を使用し、検索時にビルドやダウンロードは行いません。

## 操作

- 未割当の Enter は、自動で Migemo 確定になります。たとえば `/toukyou` を Enter で確定すると前方の「東京」などに一致します。`?` は後方検索です。
- コマンドラインの `<C-j>` が未割当であれば、`<C-j>` で変換せず通常確定できます。
- 既存のコマンドライン Enter マッピングは上書きしません。変換を組み込む場合は、既存マッピングで確定する直前に `<Plug>(goda-migemo-convert)` を追加してください。次は変換後に標準確定する最小例です。

```lua
vim.keymap.set("c", "<CR>", "<Plug>(goda-migemo-convert)<CR>")
```

変換は規定のローマ字入力だけを対象とします。先頭のマジック指定と大小文字指定は各1個まで、順不同で受け付けます。正規表現との混在、検索オフセット、空欄などは、通知せずそのまま標準検索へ渡します。変換に成功すると、履歴と `@/` に変換後の式が残ります。

起動・辞書読込・同期 RPC の障害を検出した場合は、入力を変更せず標準検索で確定し、障害を通知します。Neovim 0.12 では応答のない通常 RPC を goda.vim の設定だけで強制終了できるとは限りません。

## 検証

リポジトリルートで `bash tests/run.sh /absolute/path/to/goda.vim` を実行します。固定辞書を事前にコンパクト化し、実 Neovim・goda.vim・gomigemo で検証します。Linux でプロセス起動・辞書読込・通信試行も監視する場合は、`strace` と Python 3 を用意して `MIGEMO_TEST_TRACE=1` を付けます。
