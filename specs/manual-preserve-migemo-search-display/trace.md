# Migemo 検索確定時の入力表示の追跡表

## 出所と承認

- 入力種別は `text`、仕様 ID は `preserve-migemo-search-display`。
- 承認済みの出所は、自由入力に由来する順方向の表示要求と、調査結果との照合後に利用者が決定した適用方向および履歴の維持範囲である。
- 呼び出し元から、質問 Q6 に対して共有理解全体で進める選択が承認された記録を受領した。
- Quint の型案は、単一の検索セッションをレコードで表し、2方向・2語と Converted の記号値で表示と保存状態を区別する検査用抽象化として親が追加承認した。Q6 の要求や実装方法の変更ではない。
- Issue はない。入力原文と会話ログは保存しない。
- 基準 HEAD は `590f8f0381bb4313f539dd6bf57685510611e52e`。作業開始時のブランチは `devel`、作業ツリーはクリーンだった。
- 保存先は `specs/manual-preserve-migemo-search-display`。既存成果物はなく、新規仕様の作成だけが承認されている。
- 要求の正本は [要求一覧](requirements.md)、生成形式の正本は [分類表](classification.yaml)。

順方向の表示と Migemo 検索は自由入力に由来する。逆方向への適用と、表示以外の検索状態を維持する範囲は追加の承認済み決定である。現行コードの観察から要求を追加していない。

## 生成前に要求から定めた期待値

以下は仕様本文を生成する前に決定した。検査で使う有限の語や深さを業務上の制約にはしない。

| REQ-ID | Gherkin の例、違反例、期待値 | Quint の例、違反例、期待値 |
|---|---|---|
| REQ-001 | 両方向で `toukyou` を確定すると `/toukyou` または `?toukyou` が見える。Converted、誤った方向、前回の入力が表示されれば違反。 | Input から Confirmed になったとき、Display の方向と本文が確定直前の Direction と Original に一致する。Converted、方向の取り違え、前回値なら違反。 |
| REQ-002 | `東京`、`開始`、`東京` の2行目から `/toukyou` を確定すると3行目へ移動する。元位置のまま、または1行目なら違反。 | 分類 false。 |
| REQ-003 | 同じバッファの2行目から `?toukyou` を確定すると1行目へ移動する。元位置のまま、または3行目なら違反。 | 分類 false。 |
| REQ-004 | 表示は Original でも、検索履歴には実際に検索に使用した Converted が残る。Original に戻す、履歴を消す場合は違反。 | 確定遷移後の履歴は確定直前の Original に対応する Converted。Original、空、前回の式なら違反。 |
| REQ-005 | 表示は Original でも、`@/` は実際に検索に使用した Converted。Original に戻す、空にする場合は違反。 | 確定遷移後の検索レジスタは確定直前の Original に対応する Converted。Original、空、前回の式なら違反。 |
| REQ-006 | 両方向の Migemo 確定後の `n` は、同じ Converted と方向を持つ標準検索と同じ移動・保存状態。ローマ字検索になる場合は違反。 | 分類 false。 |
| REQ-007 | 両方向の Migemo 確定後の `N` は、同じ Converted と方向を持つ標準検索と同じ移動・保存状態。方向が逆転しない場合は違反。 | 分類 false。 |
| REQ-008 | 両方向の Migemo 確定後の空の `/` と `?` は、同じ Converted と方向を持つ標準検索と同じ結果。元のローマ字だけを再検索する場合は違反。 | 分類 false。 |
| REQ-009 | 入力と編集の途中は基準動作と同じ Original が見える。確定前に Converted または古い入力が見えれば違反。 | Input の Display はその時点の Direction と Original。編集後も古い本文、または Converted なら違反。 |
| REQ-010 | 両方向で `incsearch` が有効・無効の入力中プレビューは基準動作と同じ。確定前に Migemo 候補へ変われば違反。 | 分類 false。 |

## 形式仕様と要求ごとの照合

`spec/requirements-to-specs` が正規化、分類、期待値の決定、検証、整合性確認を担当した。Gherkin は SkillPort の `gherkin-scenario-writing`、Quint は `quint-modeling` の指示で生成した。生成先は下表のリンク先だけである。Alloy と Lean は全件 false のため、スキルの読み込み、生成、検証を省略した。

G1 は構文解析と Examples 展開、Q0 は型検査、Q1 と Q3 は標本シミュレーション、Q2 と Q4 は深さ4の有界検証である。表の結果は、生成前に決めた同じ REQ-ID の期待値と対にして読む。「意味一致」は要求と定義の手動照合であり、実装の検証成功ではない。

| REQ-ID | Gherkin の定義 | Quint の定義 | Alloy | Lean | 実測結果と意味の判定 |
|---|---|---|---|---|---|
| REQ-001 | [Confirmed の Display に Direction と Original が残る / 次の検索の Display は前回の Original と方向を再利用しない](gherkin/search_display.feature) | [confirm / openInput / confirmedDisplay / displayTransition](quint/search_display.qnt) | — | — | G1 の4例は両方向と前回値を区別する。Q0 から Q4 は成功。直前の語と方向による表示に一致。 |
| REQ-002 | [順方向の確定はローマ字がないバッファでも前方の東京へ移動する](gherkin/search_display.feature) | — | — | — | G1 は3行目への移動を期待する1例。意味一致。実際の移動は未実行。 |
| REQ-003 | [逆方向の確定はローマ字がないバッファでも後方の東京へ移動する](gherkin/search_display.feature) | — | — | — | G1 は1行目への移動を期待する1例。意味一致。実際の移動は未実行。 |
| REQ-004 | [Display を Original にしても検索履歴には Converted が残る](gherkin/search_display.feature) | [confirm / convertedHistory / historyTransition](quint/search_display.qnt) | — | — | G1 の2例は履歴を基準動作と比較する。Q0 から Q4 は成功。履歴が Original ではなく直前入力の Converted となる条件に一致。 |
| REQ-005 | [Display を Original にしても検索レジスタには Converted が残る](gherkin/search_display.feature) | [confirm / convertedRegister / registerTransition](quint/search_display.qnt) | — | — | G1 の2例は `@/` を Converted と比較する。Q0 から Q4 は成功。表示のために検索レジスタを戻さない条件に一致。 |
| REQ-006 | [Migemo 確定後の n は標準検索の繰り返しを維持する](gherkin/search_display.feature) | — | — | — | G1 の2例は方向別に標準検索と比較する。意味一致。実際の再検索は未実行。 |
| REQ-007 | [Migemo 確定後の N は標準検索の逆方向の繰り返しを維持する](gherkin/search_display.feature) | — | — | — | G1 の2例は方向別に標準検索と比較する。意味一致。実際の再検索は未実行。 |
| REQ-008 | [Migemo 確定後の空入力は標準検索の再検索を維持する](gherkin/search_display.feature) | — | — | — | G1 の4例は初回方向と再検索方向の全組み合わせ。意味一致。実際の再検索は未実行。 |
| REQ-009 | [Input の編集後も Display は基準動作と同じ Original を示す](gherkin/search_display.feature) | [editInput / openInput / inputDisplay / inputObserved](quint/search_display.qnt) | — | — | G1 の2例は編集後も未変換の表示。Q0 から Q4 は成功。Input での現在入力表示に一致。 |
| REQ-010 | [Input のプレビューは方向と incsearch に応じた基準動作を維持する](gherkin/search_display.feature) | — | — | — | G1 の4例は2方向と有効・無効を区別する。意味一致。実際のプレビューは未実行。 |

全10要求に4形式の分類がある。true は Gherkin 10件と Quint 4件の計14セルである。各定義直前の REQ-ID を確認した。`—` は false のセルにだけ使用している。

## 検証コマンドと結果

全コマンドの作業場所はリポジトリルートである。既存 Docker イメージ `requirements-to-specs-verify` の ID は `sha256:a42129882679fc840760f39e78f83e256f5923ea2f9c1f9ad1be80a5bea18f77`。イメージのビルドと更新はしていない。検証スクリプトはリポジトリを読み取り専用でマウントする。検証器の一時出力はコンテナ内で破棄し、ホストにログや補助ファイルを作っていない。

### G1: Gherkin の構文解析と展開

```sh
bash /home/masano/.ghq/neptune/srv/git/make-world/dotfiles/dot.skillport/skills/spec/requirements-to-specs/scripts/verify.sh gherkin parse specs/manual-preserve-migemo-search-display/gherkin/search_display.feature
```

期待値は構文エラーなし、全 Examples の非空の展開である。終了コードは `0`。11個の Scenario または Scenario Outline から24例を展開した。展開後の Given、When、Then を生成前の期待値と照合した。方向、表示、移動先、再検索方向、`incsearch` の値がステップ本文に反映されている。各例の When は1つである。`<CR>` はキーの表記であり、Examples の未置換パラメーターではない。

パーサーは「構文解析・Examples 展開のみ。受入テスト未実行。」と出力した。ステップ定義も実装も実行していない。実装受入テストの終了コードはない。

### Q0: 最終モデルの型検査

```sh
bash /home/masano/.ghq/neptune/srv/git/make-world/dotfiles/dot.skillport/skills/spec/requirements-to-specs/scripts/verify.sh quint typecheck specs/manual-preserve-migemo-search-display/quint/search_display.qnt
```

期待値は型エラーなし。終了コードは `0`、標準出力は空である。

### Q1: 状態条件のシミュレーション

```sh
bash /home/masano/.ghq/neptune/srv/git/make-world/dotfiles/dot.skillport/skills/spec/requirements-to-specs/scripts/verify.sh quint run specs/manual-preserve-migemo-search-display/quint/search_display.qnt --invariant=safety --witnesses editedInputSeen forwardConfirmedSeen backwardConfirmedSeen --max-steps=4 --max-samples=1000 --seed=101
```

期待値は表示と保存状態の違反なし、および各到達条件が1試行以上で観測されることである。終了コードは `0`、結果は `[ok] No violation found`。全トレースは5状態だった。

| 到達条件 | 1000試行中の観測数 |
|---|---:|
| editedInputSeen | 787 |
| forwardConfirmedSeen | 588 |
| backwardConfirmedSeen | 620 |

`forwardConfirmedSeen` と `backwardConfirmedSeen` は検索方向の記号を持つ確定状態への到達であり、実際の日本語候補への移動を検査する条件ではない。

### Q2: 状態条件の有界検証

```sh
bash /home/masano/.ghq/neptune/srv/git/make-world/dotfiles/dot.skillport/skills/spec/requirements-to-specs/scripts/verify.sh quint verify specs/manual-preserve-migemo-search-display/quint/search_display.qnt --invariant=safety --max-steps=4
```

期待値は深さ4まで反例なし。終了コードは `0`。4個の状態条件について `The outcome is: NoError` と `[ok] No violation found` を出力した。

### Q3: 直前状態に基づく独立した遷移仕様のシミュレーション

```sh
bash /home/masano/.ghq/neptune/srv/git/make-world/dotfiles/dot.skillport/skills/spec/requirements-to-specs/scripts/verify.sh quint run specs/manual-preserve-migemo-search-display/quint/search_display.qnt --main=search_display_transitions --init=observeInit --step=observeStep --invariant=transitionSafety --witnesses editSeen openInputSeen changedDirectionSeen changedOriginalSeen differentWordConfirmedSeen --max-steps=4 --max-samples=1000 --seed=101
```

期待値は直前の入力と方向に反する確定遷移なし、および各主要操作の到達例あり。終了コードは `0`、結果は `[ok] No violation found`。全トレースは5状態だった。

| 到達条件 | 1000試行中の観測数 |
|---|---:|
| editSeen | 476 |
| openInputSeen | 891 |
| changedDirectionSeen | 507 |
| changedOriginalSeen | 526 |
| differentWordConfirmedSeen | 256 |

`editSeen` は初期状態では成立せず、実際に Input の語が変わった遷移を示す。`differentWordConfirmedSeen` は、以前と異なる語で再確定した到達例である。

### Q4: 直前状態に基づく独立した遷移仕様の有界検証

```sh
bash /home/masano/.ghq/neptune/srv/git/make-world/dotfiles/dot.skillport/skills/spec/requirements-to-specs/scripts/verify.sh quint verify specs/manual-preserve-migemo-search-display/quint/search_display.qnt --main=search_display_transitions --init=observeInit --step=observeStep --invariant=transitionSafety --max-steps=4
```

期待値は深さ4まで禁止遷移の反例なし。終了コードは `0`。4個の条件について `The outcome is: NoError` と `[ok] No violation found` を出力した。

`search_display_transitions` は生成したモデルの `init` と `step` をそのまま実行し、`before` に実際の直前状態を記録する。表示、履歴、検索レジスタの期待値は `before` から独立に比較する。生成側の guard、`expression`、状態 invariant は判定に使わない。観測の追加で生成モデルの遷移を制限していない。検査用の別ファイルは作っておらず、同じ `.qnt` 内の遷移仕様を指定して再実行できる。

深さ4は、最初の確定、次の入力開始、編集、次の確定の計4遷移を含む。初期状態で両方向を選択でき、2語を区別する。Q1 と Q3 は標本検査、Q2 と Q4 はこの抽象化での深さ4までの検査である。任意長の操作列、実装の原子性、実際の描画順を証明していない。

### 段階的なモデル生成時の検査

型宣言だけの段階でも Q0 と同じ型検査を実行し、終了コードは `0` だった。編集までを生成した段階では、型検査と次のシミュレーションがともに `0` で終了した。

```sh
bash /home/masano/.ghq/neptune/srv/git/make-world/dotfiles/dot.skillport/skills/spec/requirements-to-specs/scripts/verify.sh quint run specs/manual-preserve-migemo-search-display/quint/search_display.qnt --invariant=inputDisplay --witnesses=editedInputSeen --max-steps=2 --max-samples=100 --seed=101
```

違反なし、`editedInputSeen` は100試行中72試行、全トレースは3状態だった。確定を追加した段階では、型検査と次のシミュレーションがともに `0` で終了した。

```sh
bash /home/masano/.ghq/neptune/srv/git/make-world/dotfiles/dot.skillport/skills/spec/requirements-to-specs/scripts/verify.sh quint run specs/manual-preserve-migemo-search-display/quint/search_display.qnt --invariant=safety --witnesses forwardConfirmedSeen backwardConfirmedSeen --max-steps=1 --max-samples=100 --seed=101
```

違反なし、前方確定は100試行中33試行、後方確定は13試行、全トレースは2状態だった。段階的生成時の旧内容は保存せず、最終モデルの結果を Q0 から Q4 に記録した。

### 検証環境の補足

Q2 と Q4 は、既存検証イメージ内の protobuf 生成コードに関する警告を出力した。モデルの検証は `NoError` で完了した。検証環境の依存物の安全性は検査しておらず、イメージも変更していない。

補助の構文参照 `quint-lang` は SkillPort で未登録だった。必須の生成スキル `quint-modeling` は読み込み済みである。構文と CLI の追加確認には Context7 の `/quint-co/quint` の `v0.32.0` 文書を使用した。生成スキルを他の手順で代用していない。

### C1: 対応関係と変更境界の静的照合

読み取り専用のインライン Python を `python3 -` で実行した。スクリプト本体と JSON 出力は作業セッションにある。要求の連番、4形式の分類、false の理由コメント、定義直前の REQ-ID、trace の相対リンク、G1 の再展開と各例の When 数を照合した。終了コードは `0`。要求10件、true 14セル、展開24例、壊れたリンク0件、定義の ID 不一致0件だった。

変更境界は、同じ検査で HEAD、ブランチ、追跡済み差分、ステージ済み差分、未追跡ファイル集合、symlink、空白エラーを確認した。追跡済み変更とステージ済み変更は0件。未追跡ファイルは本書末尾の5ファイルだけであり、symlink と空白エラーは0件だった。基本の Git 確認は次でも再実行した。

```sh
git rev-parse HEAD
git branch --show-current
git diff --exit-code
git diff --cached --exit-code
git status --porcelain=v1 --untracked-files=all
```

終了コードはいずれも `0`。HEAD とブランチは開始時の値を維持した。

静的照合スクリプトの最初の2試行は終了コード `1` だった。最初は新規ファイルの `git diff --no-index --check` が返す差分ありの終了値を誤って不合格にした。次はコードブロック内の Lua の呼び出し構文を Markdown リンクと誤認した。終了値と診断出力を分け、リンク検査からコードブロックを除外して再実行した。これらは検査スクリプトの訂正であり、要求、形式仕様、期待値は変更していない。

## 形式間の整合性

| 確認項目 | 判定と範囲 |
|---|---|
| 語彙 | Original、Converted、Direction、Display、Input、Confirmed は要求一覧と両形式で同じ意味。 |
| 終端性 | Confirmed から次の Input に進める。Gherkin の次の検索と矛盾しない。最終モデルで途中停止は観測していない。 |
| ガード | Input では編集と確定、Confirmed では次の入力開始が可能。Gherkin の該当前提に到達例があり、確定を前提に置くだけで到達不能にしていない。 |
| 多重度 | 構造や多重度の要求はない。単一セッションだけをモデル化し、複数ウィンドウの性質へ一般化しない。 |
| 対称性 | Gherkin の確定後表示、履歴、検索レジスタ、編集中表示には Quint の遷移と到達例がある。方向別の日本語移動、再検索、プレビューは Quint の前提だけで検証済みにしていない。 |
| 適合性 | 2方向と2語を個別に保持する。Display、履歴、検索レジスタを一つの値に集約しない。直前状態の独立検査により、生成側が Original 自体を書き換えて状態条件を満たす誤りも区別する。 |

Gherkin は Converted の誤表示、方向の取り違え、履歴と検索レジスタの Original 化、入力中の早期変換を禁止する期待結果を持つ。Quint の状態条件と独立した直前状態条件も、対象とする4要求の同じ違反を区別する。要求を弱めて結果を合わせた箇所はない。矛盾と未解決要求はない。

## 形式化で導入した判断

以下は業務要件や実装方法の追加ではない。

- 形式の分担は分類の判断である。全10要求を Gherkin、表示と保存状態に関する4要求を Quint に割り当てた。4形式それぞれの理由は [分類表](classification.yaml) に記載した。
- 共通語彙の英語名は形式間で追跡するために選んだ。実装の変数名や内部フラグ名を指定しない。
- 親が承認した検査用抽象化として、1セッション、2方向、2語、Converted の記号値を使う。確定直後を1遷移で観測するが、実装を1処理で実現することは要求しない。
- 初期入力を `toukyou` とし、編集と次の入力開始で `kyouto` に到達させる。前回値の誤利用を検査するためであり、検索語の集合を制限しない。

## モデル化していない相互作用と限界

- 日本語候補への方向別移動は REQ-002 と REQ-003 の Gherkin、`n` と `N` は REQ-006 と REQ-007、空入力は REQ-008、プレビューは REQ-010 の Gherkin に記述した。検索エンジンと標準検索の内部遷移は再実装しないため、Quint の検査結果をこれらの実際の動作へ適用しない。
- 表示を戻した後の再検索について、Gherkin は移動と保存状態を比較する。後続操作が Display をいつ上書きするかは要求されておらず、固定しない。
- 複数ウィンドウ、外部 UI、別メッセージとの競合、変換失敗、該当なしとの組み合わせは、この有限モデルに含めない。指定された表示と保存状態の分離を検査するためであり、確定要求の例外を追加するものではない。
- Migemo の正規表現生成、検索条件、ジャンプ機能は変更対象外であり、本仕様で新しい動作を定義しない。

## 調査した現行コードと補助資料

次は基準 HEAD の観察事実であり、承認済み要求へ追加した判断ではない。

両方向の `<CR>` は同じ確定用マッピングを返す。

```lua
plugin/goda_migemo.lua:35-39
35  local kind = vim.fn.getcmdtype()
36  if kind ~= "/" and kind ~= "?" then
37    return enter
38  end
39  return confirm .. "<CR>"
```

その確定用マッピングは `convert()` を呼ぶ。

```lua
plugin/goda_migemo.lua:25-27
25 vim.keymap.set("c", confirm, function()
26   converted = require("goda_migemo").convert() == true
27 end)
```

`convert()` は応答の式を検査してから検索入力欄を置換する。

```lua
lua/goda_migemo/init.lua:27-32
27     local expression = vim.fn["goda#request"](plugin, "query", word)
28     assert(type(expression) == "string" and expression ~= "" and not expression:find("[%z\r\n/?]"),
29       "invalid search expression from the Go process")
30     expression = [[\m]] .. case .. expression
31     vim.regex(expression)
32     assert(vim.fn.setcmdline(expression) == 0, "could not replace search line")
```

解釈として、検索に渡す Converted と確定後の Display を区別することが今回の要求である。表示の実現方法はこれらのコードから決めていない。

補助資料として `README.md`、`lua/goda_migemo/input.lua`、`cmd/goda-migemo/main.go`、`tests/search.lua`、既存の `specs/manual-neovim-migemo-search` を調査した。既存仕様は別の成果物であり、更新していない。現行テストの履歴と `@/` は `tests/search.lua:244-254`、プレビューは `486-553`、再検索は `556-575` に対応する。本作業で現行テストを実行したとは扱わない。

## 成果物と未実施事項

新規作成は [requirements.md](requirements.md)、[classification.yaml](classification.yaml)、本書、[Gherkin](gherkin/search_display.feature)、[Quint](quint/search_display.qnt) の5ファイル。既存ファイルの更新はない。ログファイルは作成せず、コマンドの標準出力は作業セッション、本書に検証結果と検査限界を記載した。

仕様の構文、型、標本検査、有界検証、要求との意味の照合は完了した。実装の変更と実装受入テストは未実施である。親が差分、要求対応、検証結果を最終確認する。
