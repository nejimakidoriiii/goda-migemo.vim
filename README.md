> [!IMPORTANT]
> このプロジェクトのコードは、100% 生成 AI が書いています。ハーネスエンジニアリングには [TAKT](https://github.com/nrslib/takt) を使用しています。
> 
> <p align="center">
>   <img src="https://raw.githubusercontent.com/nejimakidoriiii/goda-migemo.vim/refs/heads/asset/powered-by.svg" alt="powered by" height="60"><br>
>   <a href="https://github.com/nrslib/takt"><img src="https://raw.githubusercontent.com/nejimakidoriiii/goda-migemo.vim/refs/heads/asset/takt-logo.svg" alt="TAKT" height="80"></a>
> </p>

# goda-migemo.vim

Neovim で日本語入力に切り替えずに、ローマ字で日本語を検索できるプラグインです。たとえば `toukyou` と入力すると、Migemo 辞書を使って「東京」を探せます。

- **検索**：`/toukyou` または `?toukyou` と入力して Enter を押します。`n` と `N` で検索を繰り返せます。
- **ジャンプ**：`:GodaMigemoJump toukyou` を実行し、画面上の移動先に表示されたラベルのキーを押します。検索履歴は変わりません。

## セットアップ

Neovim 0.12 以降と Go 1.26 以降が必要です。まず lazy.nvim または手動で本プラグインと [goda.vim](https://github.com/Shougo/goda.vim) をインストールし、Go の実行ファイルをビルドします。どちらの方法でも、ビルド後に [Migemo 辞書を用意](#辞書の用意)してください。

### lazy.nvim

次の設定を lazy.nvim のプラグイン一覧に追加してください。goda.vim は動作確認済みのリビジョンを指定しています。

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

`lazy = false` を指定すると、最初の検索から Enter で Migemo 変換できます。Neovim を起動し、`:Lazy` でインストールとビルドの完了を確認してください。

### 手動

Neovim の `runtimepath` に本プラグインと goda.vim を追加してください。本プラグインのリポジトリルートで次を実行します。

```sh
data_dir="${XDG_DATA_HOME:-$HOME/.local/share}/${NVIM_APPNAME:-nvim}/goda-migemo"
mkdir -p "$data_dir"
go build -o "$data_dir/goda-migemo" ./cmd/goda-migemo
```

別の場所にビルドした場合は、`init.lua` の `vim.g.goda_migemo_bin` に実行ファイルの絶対パスを指定してください。次の辞書変換コマンドでも、同じ実行ファイルを使ってください。

### 辞書の用意

[yet-another-migemo-dict](https://github.com/oguna/yet-another-migemo-dict) の手順で UTF-8 の `migemo-dict` を用意してください。ターミナルで次を実行し、辞書をコンパクト形式に変換します。`/path/to/migemo-dict` は用意した辞書の場所に置き換えてください。Neovim の起動に `XDG_DATA_HOME` や `NVIM_APPNAME` を指定している場合は、ここでも同じ値を使ってください。

```sh
data_dir="${XDG_DATA_HOME:-$HOME/.local/share}/${NVIM_APPNAME:-nvim}/goda-migemo"
"$data_dir/goda-migemo" compact /path/to/migemo-dict "$data_dir/migemo.compact"
```

lazy.nvim の設定例では、環境変数 `GODA_MIGEMO_DICT` が未設定なら上のコマンドで作成した辞書を使います。手動でインストールした場合は、次の設定を `init.lua` に追加してください。辞書を別の場所に保存した場合は、`GODA_MIGEMO_DICT` にその絶対パスを指定してください。

```lua
vim.env.GODA_MIGEMO_DICT = vim.fn.stdpath("data") .. "/goda-migemo/migemo.compact"
```

### 動作確認

Neovim を再起動し、「東京」を含む行の前にカーソルを置いてください。`/toukyou` と入力して Enter を押すと、カーソルが「東京」に移動します。移動しない場合は、[Enter の割り当て](#enter-の割り当て)も確認してください。

Go プロセスは最初の Migemo 変換またはファジー照合のときに起動し、ローカルの辞書を読み込みます。変換には [gomigemo](https://github.com/oguna/gomigemo) を使います。検索時にビルドやダウンロードは行いません。

## ローマ字で検索する

`/` で前方、`?` で後方を検索します。入力中は Neovim 標準の `incsearch` が働き、Enter を押した時点で検索語を Migemo の正規表現に変換します。コマンドラインの `<C-j>` が未割り当てなら、Enter の代わりに `<C-j>` を押すと変換せずに検索できます。

変換後も、コマンドラインには入力した検索語が `/toukyou` のように表示されます。検索履歴と検索レジスタ `@/` には変換後の正規表現が残るため、`n` と `N` でも日本語を検索できます。

### 変換する入力

検索語全体がローマ字の読みとして認識できる場合に変換します。`'magic'` の設定にかかわらず、検索語の先頭には次の指定をそれぞれ 1 つまで、どちらの順序でも付けられます。

- マジックモード：`\v`、`\m`、`\M`、`\V`
- 大文字と小文字の区別：`\c`（区別しない）、`\C`（区別する）。省略時は `ignorecase` と `smartcase` の設定に従います。

`^toukyou` のような正規表現、`/toukyou/e` のように検索オフセットを付けた入力、空の検索語は変換せず、Neovim の標準検索に渡します。辞書の読み込みなどで変換に失敗した場合は、エラーを通知し、元の入力で検索します。

### Enter の割り当て

コマンドラインの Enter に既存のマッピングがある場合、本プラグインは上書きしません。`:verbose cmap <CR>` で割り当てを確認できます。既存のマッピングで Migemo 変換を使うには、確定操作の直前に `<Plug>(goda-migemo-convert)` を入れてください。次は変換してから標準の Enter で確定する例です。

```lua
vim.keymap.set("c", "<CR>", "<Plug>(goda-migemo-convert)<CR>")
```

## 画面内の候補にジャンプする

`:GodaMigemoJump` を実行し、`Jump>` に続けて検索語を入力してください。入力するたびに候補が更新されます。移動先に表示された大文字のキーを押すと、その位置にジャンプします。ジャンプは検索履歴と `@/` を変更しません。

| キー | 操作 |
| --- | --- |
| ラベルのキー | その候補に移動 |
| Enter | 最上位の候補に移動 |
| Backspace または `<C-h>` | 末尾の 1 文字を削除 |
| `<C-u>` | 入力をすべて削除 |
| Esc | ジャンプを取り消す |

Migemo 変換の対象外の入力では、入力した文字が順番に現れる箇所を探します（ファジー照合）。Migemo 変換に失敗した場合も、エラーを通知してから元の入力でファジー照合を続けます。

既定では、現在のタブでフォーカスを移せるウィンドウの表示行が対象です。オペレータ待機モードでは、現在のウィンドウだけが対象です。

### 検索語を指定して始める

| コマンド例 | 最初の入力 |
| --- | --- |
| `:GodaMigemoJump toukyou` | `toukyou` |
| `:GodaMigemoJumpReg z` | レジスタ `z` の内容 |
| `:GodaMigemoJumpExpand <cword>` | カーソル位置の単語 |
| `:GodaMigemoJumpRepeat` | 前回のジャンプで入力した変換前の検索語 |

### キーを割り当てる

ジャンプを開始するキーは既定では割り当てていません。次の例では、ノーマル、ビジュアル、オペレータ待機の各モードで `s` をジャンプの開始、`S` を前回の入力での再検索に使います。`s` と `S` の元の操作を残す場合は、別のキーを指定してください。

```lua
vim.keymap.set({ "n", "x", "o" }, "s", "<Cmd>GodaMigemoJump<CR>")
vim.keymap.set({ "n", "x", "o" }, "S", "<Cmd>GodaMigemoJumpRepeat<CR>")
```

### Lua から呼び出す

`require("goda_migemo").jump({ input = "toukyou" })` で検索語を指定してジャンプを開始できます。`input` には `{ reg = "z" }` や `{ expand = "<cword>" }` も指定できます。前回の入力を使うには、`input` の代わりに `do_repeat = true` を指定してください。

オプションは呼び出しごとに指定します。次の例では、ジャンプ先を現在のウィンドウに限定します。

```lua
require("goda_migemo").jump({ multi_window = false })
```

| オプション | 既定値 | 用途 |
| --- | --- | --- |
| `accept_keys` | `"JFKDLSAHGNUVRBYTMICEOXWPQZ"` | ラベルに使う文字と割り当て順 |
| `accept_best_key` | `"<Enter>"` | 最上位の候補に移動するキー |
| `multi_window` | `true` | ほかのウィンドウも検索する |
| `increase_cmd_height_if_zero` | `true` | `cmdheight` が 0 のとき、ジャンプの間だけ 1 にする |
| `debug` | `false` | 候補の順位またはスコアを表示する |

## 着想を得たプラグイン

- [lambdalisue/vim-kensaku-search](https://github.com/lambdalisue/vim-kensaku-search)：`/` と `?` でのローマ字による日本語検索
- [rlane/pounce.nvim](https://github.com/rlane/pounce.nvim)：画面上の候補をラベルで選ぶジャンプ操作
