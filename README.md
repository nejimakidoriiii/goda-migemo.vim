# goda-migemo.vim

Neovim 0.12 以降の `/`・`?` で、Enter 確定時にローマ字の検索語を Migemo 変換します。入力中は Neovim 標準の `incsearch` がそのまま働きます。

## セットアップ

Go 1.26 以降が必要です。[goda.vim](https://github.com/Shougo/goda.vim) のテスト済みリビジョンは `4716a935a3530bc297c60ebc62408a1d922d2579` です。

### lazy.nvim

```lua
return {
	url = "ssh://git@github.com/nejimakidoriiii/goda-migemo.vim.git",
	lazy = false,
	dependencies = {
		{ "Shougo/goda.vim", commit = "4716a935a3530bc297c60ebc62408a1d922d2579" },
	},
	build = function(plugin)
		local dir = vim.fn.stdpath("data") .. "/goda-migemo"
		vim.fn.mkdir(dir, "p")
		local result = vim.system(
			{ "go", "build", "-o", dir .. "/goda-migemo", "./cmd/goda-migemo" },
			{ cwd = plugin.dir, text = true }
		):wait()
		if result.code ~= 0 then
			error(result.stderr)
		end
	end,
	init = function()
		vim.env.GODA_MIGEMO_DICT = vim.env.GODA_MIGEMO_DICT
			or (vim.fn.stdpath("data") .. "/goda-migemo/migemo.compact")
	end,
}
```

`lazy = false` は、最初の検索から Enter マッピングを使えるようにするための指定です。Go プロセスは Neovim の起動時には起動しません。Neovim を起動し、`:Lazy` でインストールとビルドの完了を確認してから、[辞書の用意](#辞書の用意)に進んでください。

### 手動

Neovim の `runtimepath` に本プラグインと goda.vim を追加してください。本プラグインのリポジトリルートで次を実行します。

```sh
data_dir="${XDG_DATA_HOME:-$HOME/.local/share}/${NVIM_APPNAME:-nvim}/goda-migemo"
mkdir -p "$data_dir"
go build -o "$data_dir/goda-migemo" ./cmd/goda-migemo
```

別の場所にビルドした場合は、最初の変換またはファジー照合のうち、先に行う操作より前に `vim.g.goda_migemo_bin` にバイナリの絶対パスを指定してください。

### 辞書の用意

[yet-another-migemo-dict](https://github.com/oguna/yet-another-migemo-dict) の手順で UTF-8 の `migemo-dict` を用意してください。ターミナルで次を実行し、辞書をコンパクト形式に変換します。`/path/to/migemo-dict` は用意した辞書の場所に置き換えてください。Neovim の起動に `XDG_DATA_HOME` や `NVIM_APPNAME` を指定している場合は、ここでも同じ値を使ってください。

```sh
data_dir="${XDG_DATA_HOME:-$HOME/.local/share}/${NVIM_APPNAME:-nvim}/goda-migemo"
"$data_dir/goda-migemo" compact /path/to/migemo-dict "$data_dir/migemo.compact"
```

lazy.nvim の設定例では、この場所の辞書を使います。手動でインストールした場合や辞書を別の場所に置いた場合は、Neovim を起動する環境で `GODA_MIGEMO_DICT` にコンパクト辞書の絶対パスを設定してください。上のコマンドが生成した辞書を指定するには、同じターミナルで `export GODA_MIGEMO_DICT="$data_dir/migemo.compact"` を実行します。

辞書を用意したら Neovim を起動し、`/toukyou` を Enter で確定して検索を試してください。Go プロセスは最初の変換またはファジー照合で起動し、ローカル辞書を読みます。変換には [gomigemo](https://github.com/oguna/gomigemo) を使用し、検索時にビルドやダウンロードは行いません。

## 操作

- 未割当の Enter は、自動で Migemo 確定になります。たとえば `/toukyou` を Enter で確定すると前方の「東京」などに一致します。`?` は後方検索です。
- コマンドラインの `<C-j>` が未割当であれば、`<C-j>` で変換せず通常確定できます。
- 既存のコマンドライン Enter マッピングは上書きしません。変換を組み込む場合は、既存マッピングで確定する直前に `<Plug>(goda-migemo-convert)` を追加してください。次は変換後に標準確定する最小例です。

```lua
vim.keymap.set("c", "<CR>", "<Plug>(goda-migemo-convert)<CR>")
```

変換は規定のローマ字入力だけを対象とします。先頭のマジック指定と大小文字指定は各1個まで、順不同で受け付けます。正規表現との混在、検索オフセット、空欄などは、通知せずそのまま標準検索へ渡します。変換に成功すると、履歴と `@/` に変換後の式が残ります。

起動・辞書読込・同期 RPC の障害を検出した場合は、入力を変更せず標準検索で確定し、障害を通知します。Neovim 0.12 では応答のない通常 RPC を goda.vim の設定だけで強制終了できるとは限りません。

### ジャンプ

- `:GodaMigemoJump [入力]` は空または指定した入力で開始します。
- `:GodaMigemoJumpReg z` はレジスタ `z`、`:GodaMigemoJumpExpand <cword>` は式の展開結果で開始します。
- `:GodaMigemoJumpRepeat` は直前の変換前の入力で候補を求め直します。

表示中のラベルで候補を選び、Enter で最上位を選びます。Escape で取り消し、Backspace または `<C-h>` で末尾の1文字を削除し、`<C-u>` で入力を消去します。変換対象外の入力はファジー照合します。変換に失敗した場合は通知し、元の入力でファジー照合を続けます。ジャンプは検索履歴と `@/` を変更しません。

既定のジャンプ用キーマップはありません。通常・ビジュアル・オペレータ待機モードで同じキーを使う例です。

```lua
vim.keymap.set({ "n", "x", "o" }, "s", "<Cmd>GodaMigemoJump<CR>")
vim.keymap.set({ "n", "x", "o" }, "S", "<Cmd>GodaMigemoJumpRepeat<CR>")
```

Lua では `require("goda_migemo").jump({ input = "toukyou" })` のように呼び出します。
`input` には `{ reg = "z" }` や `{ expand = "<cword>" }` も指定できます。
繰り返しは `{ do_repeat = true }` です。設定の既定値は次のとおりです。

```lua
require("goda_migemo").jump({
  accept_keys = "JFKDLSAHGNUVRBYTMICEOXWPQZ",
  accept_best_key = "<Enter>",
  multi_window = true,
  debug = false,
})
```

探索対象は現在タブのフォーカス可能な窓の可視行です。`multi_window = false` のときと、オペレータ待機中は現在窓だけを探索します。

## 検証

リポジトリルートで `bash tests/run.sh /absolute/path/to/goda.vim` を実行します。固定辞書を事前にコンパクト化し、実 Neovim・goda.vim・gomigemo で検証します。Linux でプロセス起動・辞書読込・通信試行も監視する場合は、`strace` と Python 3 を用意して `MIGEMO_TEST_TRACE=1` を付けます。
