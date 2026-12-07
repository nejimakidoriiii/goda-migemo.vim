# Neovim の Migemo 検索の追跡表

## 入力と承認

- 入力種別: `session`
- 識別子: `neovim-migemo-search`
- 出力先: `specs/manual-neovim-migemo-search`
- 出所: 現在の会話で承認された Neovim の Migemo 検索の機能1。Issue なし。
- 承認記録: 共有理解全体について「形式仕様の作成に進む」が選択された旨を呼び出し元から受領した。
- 追加承認: 親から Gherkin と Quint の分担および単一の同期検索を有限状態にする型案が、共有理解を変えない検査用抽象化として承認された。
- 基準 HEAD: `85309d705875efc193b7ab8f717e720be8ddc6e0`、ブランチ `devel`。
- 要求の正本: [要求一覧](requirements.md)。生成形式の正本: [分類表](classification.yaml)。

承認済みの根拠はプロジェクトの `AGENTS.md` の機能1、`vim-kensaku-search` の検索欄置換と既定判定、`goda.vim` の同期 RPC と Neovim のタイムアウト制約、固定辞書を使った過去のヘッドレス検証である。入力原文および会話ログは保存しない。

## 生成前に要求から定めた期待値

次の期待値は生成モデルの実測結果から採らない。各 REQ-ID に対応する形式の定義と実測結果を生成後に照合する。

| REQ-ID | Gherkin の例と期待値 | Quint の例と期待値 |
|---|---|---|
| REQ-001 | Neovim 0.12 以降、実際の Go・goda.vim の組み合わせで検索可能 | 対象外 |
| REQ-002 | 2行目から `/toukyou` を確定すると3行目の `東京` へ移動 | 対象外 |
| REQ-003 | 2行目から `?toukyou` を確定すると1行目の `東京` へ移動 | 対象外 |
| REQ-004 | magic、nomagic、各先頭マジック指定のいずれでも `東京` に一致 | 対象外 |
| REQ-005 | 入力中は検索欄が Original、Enter 確定でだけ Converted | Input で Converted または要求開始が生じれば違反 |
| REQ-006 | 入力中の incsearch の結果は同じ入力の標準 Neovim と一致 | 対象外 |
| REQ-007 | `toukyou`、`Toukyou`、`n`、`-` は対象、`abc`、日本語は対象外 | 対象外 |
| REQ-008 | `\v\ctoukyou` と `\c\vtoukyou` は対象、重複と末尾指定は対象外 | 対象外 |
| REQ-009 | `\c` は大小文字を無視し、`\C` は区別し、明示指定は Converted に残る | 対象外 |
| REQ-010 | ignorecase と smartcase を変換前の検索語に適用した結果を維持 | 対象外 |
| REQ-011 | `toukyou.*`、`toukyou/e` は Original のまま標準検索へ | Excluded から Converted または Waiting への遷移は違反 |
| REQ-012 | 対象外入力でプラグインの対象外通知なし | Excluded の確定時に notified が真なら違反 |
| REQ-013 | 未割り当て CR の有効化後に Enter で Migemo 検索 | 対象外 |
| REQ-014 | 既存 CR の定義と実行結果が不変 | 対象外 |
| REQ-015 | 利用者が Plug を組み込んだ既存マッピングで Migemo 検索 | 対象外 |
| REQ-016 | C-j が未割り当ての条件付きの通常確定案内を読める | 対象外 |
| REQ-017 | 未割り当て C-j ではローマ字のまま標準検索 | Plain から Waiting または Converted への遷移は違反 |
| REQ-018 | 履歴の直近検索式が Converted と等しい | 対象外 |
| REQ-019 | 検索レジスタが Converted と等しい | 対象外 |
| REQ-020 | n と N は同じ式・方向・状態の標準 Neovim と一致 | 対象外 |
| REQ-021 | 空の / と ? は同じ検索状態の標準 Neovim と一致 | 対象外 |
| REQ-022 | * と # は同じバッファ・状態の標準 Neovim と一致 | 対象外 |
| REQ-023 | 検出した起動・辞書・RPC の障害を通知 | 検出障害の遷移後に notified が偽なら違反 |
| REQ-024 | 検出障害時は Original による標準検索を確定 | 検出障害の遷移後が Confirmed かつ Original 以外なら違反 |
| REQ-025 | 配布構成は gomigemo と指定の辞書を利用 | 対象外 |
| REQ-026 | セットアップで実行バイナリを得る | 対象外 |
| REQ-027 | セットアップでローカルのコンパクト辞書を得る | 対象外 |
| REQ-028 | ローカルの辞書を起動時に使い、cold と warm で検索 | 対象外 |
| REQ-029 | cold と warm の確定でビルド禁止に違反しない | 確定経路で setupWork が Build なら違反 |
| REQ-030 | cold と warm の確定でダウンロード禁止に違反しない | 確定経路で setupWork が Download なら違反 |
| REQ-031 | 対象外 | 要求開始後は Waiting、成功応答後は Confirmed と Converted。無応答の完了は要求しない |
| REQ-032 | 固定辞書と実際の実行系で実装受入検証する | 対象外 |

## 形式仕様と照合結果

Gherkin は SkillPort の `gherkin-scenario-writing`、Quint は `quint-modeling` を読み込んで生成した。親の `requirements-to-specs` が形式の選定、期待値の決定、検証と整合性確認を担当した。Alloy と Lean は全件 false のため、スキルの読み込み、生成と検証を省略した。

次表の結果を、上の同じ REQ-ID・形式の期待値と対にして読む。G1 と G2 は構文解析・展開の実測結果、Q0 は型検査、Q1 と Q3 はシミュレーション、Q2 と Q4 は有界検証を表す。「意味一致」は要求と展開後のステップ、または要求とモデル定義の手動照合であり、実装の検証成功ではない。`—` は分類表の false に限る。

| REQ-ID | Gherkin の定義 | Quint の定義 | Alloy | Lean | 実測結果と意味の判定 |
|---|---|---|---|---|---|
| REQ-001 | [未起動と起動済みの双方で指定方向の東京へ移動する](gherkin/search.feature) | — | — | — | G1 成功、前提の実行系が一致 |
| REQ-002 | [未起動と起動済みの双方で指定方向の東京へ移動する](gherkin/search.feature) | — | — | — | G1 の `/` 2例は3行目、意味一致 |
| REQ-003 | [未起動と起動済みの双方で指定方向の東京へ移動する](gherkin/search.feature) | — | — | — | G1 の `?` 2例は1行目、意味一致 |
| REQ-004 | [マジックモードと先頭マジック指定に依存せず東京を検索する](gherkin/search.feature) | — | — | — | G1 の10例が東京への一致を期待、意味一致 |
| REQ-005 | [入力中は Original のままで incsearch だけが標準動作する / Enter 確定で初めて検索欄を Converted に置き換える](gherkin/search.feature) | [typeInput / beginRequest / inputUnconverted / typingPreservesOriginal / requestGuardBefore / successWasWaiting](quint/search.qnt) | — | — | G1 意味一致、Q0–Q4 成功、入力中の不変と直前条件が一致 |
| REQ-006 | [入力中は Original のままで incsearch だけが標準動作する](gherkin/search.feature) | — | — | — | G1 の有効・無効2例が標準動作と比較、意味一致 |
| REQ-007 | [移植元の本文判定を満たす検索語だけを変換する / 対象外入力は無通知で Original の標準検索に渡す](gherkin/search.feature) | — | — | — | G1 の本文6例と対象外10例で許可・非対象の逆転なし |
| REQ-008 | [マジックモードと先頭マジック指定に依存せず東京を検索する / マジック指定と大小文字指定を各1個まで任意の順序で受け入れる / 対象外入力は無通知で Original の標準検索に渡す](gherkin/search.feature) | — | — | — | G1 の指定の順序・個数・位置を照合、意味一致 |
| REQ-009 | [マジック指定と大小文字指定を各1個まで任意の順序で受け入れる / 明示的な大小文字指定をオプションより優先する](gherkin/search.feature) | — | — | — | G1 の保持10例と優先2例が一致 |
| REQ-010 | [明示指定がなければ変換前の検索語で大小文字の扱いを決める](gherkin/search.feature) | — | — | — | G1 の6例で変換前の語を使うことが一致 |
| REQ-011 | [対象外入力は無通知で Original の標準検索に渡す](gherkin/search.feature) | [confirmOriginal / excludedUnconverted / excludedOrPlainBefore](quint/search.qnt) | — | — | G1 意味一致、Q0–Q4 成功、対象外の事前条件を独立に確認 |
| REQ-012 | [対象外入力は無通知で Original の標準検索に渡す](gherkin/search.feature) | [confirmOriginal / excludedUnconverted / excludedOrPlainBefore](quint/search.qnt) | — | — | G1 意味一致、Q0–Q4 成功、無通知が一致 |
| REQ-013 | [未割り当ての CR では Migemo 確定を自動で使える](gherkin/setup.feature) | — | — | — | G2 成功、未割り当てという条件と結果が一致 |
| REQ-014 | [既存の CR マッピングを上書きしない](gherkin/setup.feature) | — | — | — | G2 成功、定義と実行結果の不変が一致 |
| REQ-015 | [利用者が既存マッピングへ Plug の変換操作を組み込める](gherkin/setup.feature) | — | — | — | G2 成功、利用者が組み込む前提が一致 |
| REQ-016 | [未割り当ての C-j による通常確定の条件を案内する](gherkin/setup.feature) | — | — | — | G2 成功、未割り当て条件を含む案内が一致 |
| REQ-017 | [未割り当ての C-j は Eligible な語も Original のまま確定する](gherkin/search.feature) | [confirmOriginal / plainUnconverted / excludedOrPlainBefore](quint/search.qnt) | — | — | G1 意味一致、Q0–Q4 成功、Plain の事前条件を独立に確認 |
| REQ-018 | [成功した Converted が標準の履歴と検索レジスタに残る](gherkin/search.feature) | — | — | — | G1 成功、履歴を Converted と比較、意味一致 |
| REQ-019 | [成功した Converted が標準の履歴と検索レジスタに残る](gherkin/search.feature) | — | — | — | G1 成功、`@/` を Converted と比較、意味一致 |
| REQ-020 | [n と N は Converted を持つ標準検索の動作に従う](gherkin/search.feature) | — | — | — | G1 の2例が同じ式・方向の標準動作と比較、意味一致 |
| REQ-021 | [空の検索は標準検索の動作に従う](gherkin/search.feature) | — | — | — | G1 の `/` と `?` の2例が標準動作と比較、意味一致 |
| REQ-022 | [単語検索は標準検索の動作に従う](gherkin/search.feature) | — | — | — | G1 の `*` と `#` の2例が標準動作と比較、意味一致 |
| REQ-023 | [検出障害を通知して Original の標準検索を確定する](gherkin/search.feature) | [detectStartFailure / detectFailure / detectedFailureFallback / detectedFailureTransition](quint/search.qnt) | — | — | G1 の3障害例が一致、Q0–Q4 成功、通知条件一致 |
| REQ-024 | [検出障害を通知して Original の標準検索を確定する](gherkin/search.feature) | [detectStartFailure / detectFailure / detectedFailureFallback / detectedFailureTransition](quint/search.qnt) | — | — | G1 の3障害例が一致、Q0–Q4 成功、Original で確定する条件が一致 |
| REQ-025 | [配布する変換器は指定のライブラリと辞書を使う](gherkin/setup.feature) | — | — | — | G2 成功、ライブラリ名と辞書の出所が一致 |
| REQ-026 | [セットアップで Go バイナリを用意する](gherkin/setup.feature) | — | — | — | G2 成功、セットアップ時のビルドが一致 |
| REQ-027 | [セットアップでローカルのコンパクト辞書を用意する](gherkin/setup.feature) | — | — | — | G2 成功、セットアップ時の変換が一致 |
| REQ-028 | [プロセス起動時にローカルのコンパクト辞書を読み込む](gherkin/setup.feature) / [未起動と起動済みの双方で指定方向の東京へ移動する](gherkin/search.feature) | — | — | — | G1・G2 成功、ローカル読み込みと cold・warm の条件が一致 |
| REQ-029 | [遅延起動を含む検索確定はビルドとダウンロードを行わない](gherkin/search.feature) | [beginRequest / noBuild / noSetupTransition](quint/search.qnt) | — | — | G1 意味一致、Q0–Q4 成功、起動とビルドを分離 |
| REQ-030 | [遅延起動を含む検索確定はビルドとダウンロードを行わない](gherkin/search.feature) | [beginRequest / noDownload / noSetupTransition](quint/search.qnt) | — | — | G1 意味一致、Q0–Q4 成功、起動とダウンロードを分離 |
| REQ-031 | — | [beginRequest / succeed / awaitResponse / synchronousWaiting / requestGuardBefore / successWasWaiting](quint/search.qnt) | — | — | Q0–Q4 成功、Waiting を経る安全性が一致。完了期限は対象外 |
| REQ-032 | [未起動と起動済みの双方で指定方向の東京へ移動する](gherkin/search.feature) | — | — | — | G1 成功、固定辞書と実物の実行系という受入前提が一致 |

全32要求に4形式の分類があり、true は Gherkin 31件と Quint 9件の計40セルである。各リンク先の該当定義に REQ-ID があることを確認した。Examples は入力中の設定、指定順、方向、プロセス状態、障害種別が展開後のステップに反映される。未置換の Examples パラメーターと、When が0個または複数の例はない。

## 正確な検証コマンドと結果

すべてリポジトリのルート `/home/masano/.ghq/github-private.com/nejimakidoriiii/goda-migemo.vim` で実行した。既存の Docker イメージ `requirements-to-specs-verify` を使用した。イメージ ID は `sha256:a42129882679fc840760f39e78f83e256f5923ea2f9c1f9ad1be80a5bea18f77` である。検証スクリプトは入力を読み取り専用でマウントし、一時出力を終了時に破棄する。

### G1: 検索シナリオの構文解析と展開

```sh
bash /home/masano/.ghq/neptune/srv/git/make-world/dotfiles/dot.skillport/skills/spec/requirements-to-specs/scripts/verify.sh gherkin parse specs/manual-neovim-migemo-search/gherkin/search.feature
```

期待値は構文エラーなし、非空の例への展開である。終了コードは `0`。16個の Scenario または Scenario Outline から64例を展開した。出力の `/` の例は「3行目」、`?` の例は「1行目」であり、Stopped と Started の両条件が含まれる。パーサーは「構文解析・Examples 展開のみ。受入テスト未実行。」と出力した。

### G2: セットアップと操作選択の構文解析

```sh
bash /home/masano/.ghq/neptune/srv/git/make-world/dotfiles/dot.skillport/skills/spec/requirements-to-specs/scripts/verify.sh gherkin parse specs/manual-neovim-migemo-search/gherkin/setup.feature
```

期待値は構文エラーなし、非空の例への展開である。終了コードは `0`。8個の Scenario を8例に展開した。G1 と合計72例である。パーサーは受入テスト未実行と明示した。

G1 と G2 の展開後の Given・When・Then を生成前の期待値と照合した。許可と非対象の逆転、対象の取り違え、要求にない通知文面や設定名の固定はない。ステップ定義による実装の実行はしていない。

### Q0: 最終モデルの型検査

```sh
bash /home/masano/.ghq/neptune/srv/git/make-world/dotfiles/dot.skillport/skills/spec/requirements-to-specs/scripts/verify.sh quint typecheck specs/manual-neovim-migemo-search/quint/search.qnt
```

期待値は型エラーなし。終了コードは `0`、標準出力は空。型定義だけの段階と Input の編集までの段階でも同じコマンドを実行し、それぞれ `0` だった。

段階的生成の Input までのモデルには、次も実行した。終了コードは `0`、`No violation found`、`inputSeen` は100試行中100試行、トレースは全件3状態だった。

```sh
bash /home/masano/.ghq/neptune/srv/git/make-world/dotfiles/dot.skillport/skills/spec/requirements-to-specs/scripts/verify.sh quint run specs/manual-neovim-migemo-search/quint/search.qnt --invariant=inputUnconverted --witnesses=inputSeen --max-steps=2 --max-samples=100 --seed=101
```

### Q1: 状態安全条件のシミュレーション

```sh
bash /home/masano/.ghq/neptune/srv/git/make-world/dotfiles/dot.skillport/skills/spec/requirements-to-specs/scripts/verify.sh quint run specs/manual-neovim-migemo-search/quint/search.qnt --invariant=safety --witnesses inputSeen waitingSeen convertedSeen excludedSeen plainSeen startFailureSeen responseFailureSeen --max-steps=7 --max-samples=1000 --seed=101
```

期待値は違反なし、および各主要な遷移先への到達が1件以上である。終了コードは `0`。出力は `[ok] No violation found`。全トレースが8状態で、意図しない途中停止はない。

| 到達条件 | 1000試行中の観測数 |
|---|---:|
| inputSeen | 1000 |
| waitingSeen | 396 |
| convertedSeen | 167 |
| excludedSeen | 671 |
| plainSeen | 417 |
| startFailureSeen | 130 |
| responseFailureSeen | 175 |

### Q2: 状態安全条件の有界検証

```sh
bash /home/masano/.ghq/neptune/srv/git/make-world/dotfiles/dot.skillport/skills/spec/requirements-to-specs/scripts/verify.sh quint verify specs/manual-neovim-migemo-search/quint/search.qnt --invariant=safety --max-steps=7
```

期待値は深さ7まで反例なし。終了コードは `0`。Apalache `0.62.1` は8個の状態条件について検査し、`The outcome is: NoError` と `[ok] No violation found` を出力した。

### Q3: 独立した直前状態の観測仕様のシミュレーション

```sh
bash /home/masano/.ghq/neptune/srv/git/make-world/dotfiles/dot.skillport/skills/spec/requirements-to-specs/scripts/verify.sh quint run specs/manual-neovim-migemo-search/quint/search.qnt --main=search_transition_checks --init=observeInit --step=observeStep --invariant=transitionSafety --witnesses coldRequestSeen waitingContinuesSeen --max-steps=7 --max-samples=1000 --seed=101
```

期待値は直前状態に基づく禁止遷移なし、cold 起動と待機継続の双方に到達例あり。終了コードは `0`。出力は `[ok] No violation found`。`coldRequestSeen` は155試行、`waitingContinuesSeen` は121試行で観測した。全トレースが8状態である。

### Q4: 独立した直前状態の観測仕様の有界検証

```sh
bash /home/masano/.ghq/neptune/srv/git/make-world/dotfiles/dot.skillport/skills/spec/requirements-to-specs/scripts/verify.sh quint verify specs/manual-neovim-migemo-search/quint/search.qnt --main=search_transition_checks --init=observeInit --step=observeStep --invariant=transitionSafety --max-steps=7
```

期待値は深さ7まで禁止遷移の反例なし。終了コードは `0`。出力は `The outcome is: NoError` と `[ok] No violation found`。

`search_transition_checks` は生成した `search` の `init` と `step` をそのまま実行し、`before` に実際の遷移直前の状態を記録する。同モジュールの条件は `canRequest` や `safety` を参照せず、要求から決めた前提と結果を直接比較する。状態条件だけでは見落とす、Excluded から要求開始への遷移や Waiting を経ない成功を区別する。観測の追加は `search` の遷移を制限しない。独立した遷移仕様も許可された同じ `.qnt` 内に置き、作業用モジュールは作っていない。

深さ7は、`Idle → Input → Waiting → Confirmed` の3遷移、次の検索の3遷移、入力編集1遷移を含む。初回未起動と起動済みの双方を初期状態に含める。Q1 と Q3 は標本検査、Q2 と Q4 はこの抽象化の深さ7までの有界検証である。範囲外の操作列や実装の正しさを証明しない。

### 訂正した実行引数の失敗

最初に実行した次の2コマンドは、`--witnesses` の複数条件をカンマ区切りにしたため、双方とも終了コード `1` で `QNT501` と `Argument error` を出力した。モデルは実行されなかった。Q1 と Q3 の空白区切りへ訂正して成功した。要求、モデル、期待値は変更していない。

```sh
bash /home/masano/.ghq/neptune/srv/git/make-world/dotfiles/dot.skillport/skills/spec/requirements-to-specs/scripts/verify.sh quint run specs/manual-neovim-migemo-search/quint/search.qnt --invariant=safety --witnesses=inputSeen,waitingSeen,convertedSeen,excludedSeen,plainSeen,startFailureSeen,responseFailureSeen --max-steps=7 --max-samples=1000 --seed=101
bash /home/masano/.ghq/neptune/srv/git/make-world/dotfiles/dot.skillport/skills/spec/requirements-to-specs/scripts/verify.sh quint run specs/manual-neovim-migemo-search/quint/search.qnt --main=search_transition_checks --init=observeInit --step=observeStep --invariant=transitionSafety --witnesses=coldRequestSeen,waitingContinuesSeen --max-steps=7 --max-samples=1000 --seed=101
```

有界検証器は protobuf の生成コードに関する脆弱性の警告も出力した。検査は `NoError` で終了したが、検証環境の依存物の安全性を確認したことにはならない。検証環境の更新は行っていない。

## 形式間の整合性

| 確認項目 | 判定と範囲 |
|---|---|
| 語彙 | `Input`、`Waiting`、`Confirmed`、`Eligible`、`Excluded`、`Migemo`、`Plain`、`Original`、`Converted`、`Stopped`、`Started` は要求一覧と同じ意味。 |
| 終端性 | `Confirmed` は終了して操作不能になる状態ではなく、次の検索を開始できる。Gherkin の繰り返し検索と矛盾しない。`Waiting` だけが無応答のまま続くことを許す。 |
| ガード | Migemo かつ Eligible の Input だけが要求を開始する。Excluded または Plain は Original の確定へ進む。Q3・Q4 は遷移前の条件を独立に検査した。 |
| 多重度 | Alloy を必要とする所有関係や件数の制約はない。Quint は単一の同期検索を扱う抽象化であり、複数ウィンドウの相互作用を検査したとはしない。 |
| 対称性 | Gherkin の変換成功、対象外の通常確定、Plain、検出障害時の通常確定には、Quint の到達例がある。成功を前提に置くだけで到達不能にしていない。 |
| 適合性 | 具体的な文字列やカーソル位置は Gherkin で区別し、Quint は対象判定と結果の分類だけを受け取る。対象外と Plain、未起動と起動済みは集約して消していない。深さ7は検査する前提と操作を含む。 |

## 観察事実と承認済みの判断の区別

現行プロジェクトの追跡済みファイルは `LICENSE` のみであり、実装と関連テストはない。適用される `AGENTS.md` の機能1を確認した。機能2は本仕様に取り込んでいない。

移植元 `vim-kensaku-search`、コミット `9568c2b174a9cf31bd9922c0a991117f4dd4f0c3` の観察事実は、検索種別を調べて検索欄の置換用キー列を返すことに限る。

```vim
autoload/kensaku_search.vim:3-7
3  if l:cmdtype ==# '/' || l:cmdtype ==# '?'
4    let l:cmdline = getcmdline()
5    if l:cmdline =~# g:kensaku_search#pattern
6      let l:extracted = matchstr(l:cmdline, g:kensaku_search#pattern)
7      return "\<C-u>\\v" .. kensaku#query(l:extracted)
```

既定の本文判定は同じファイルの18–21行目を根拠に要求一覧へ定義した。`doc/kensaku_search.jax:59-70` は `<Plug>` を `<CR>` に組み込む例と `<C-j>` による確定を説明する。自動有効化、既存マッピングの保護、許容する先頭指定の限定、大小文字の方針は、この資料から自動追加した要求ではなく、共有理解で承認された判断である。

`goda.vim`、コミット `4716a935a3530bc297c60ebc62408a1d922d2579` の `doc/goda.txt:334-341` は、0.13 より前の Neovim の通常要求が処理の終了まで待機する制約を記述している。これは承認された同期方式の非保証を説明する資料であり、期限や非同期方式を要求に追加する根拠にはしない。

`gomigemo`、コミット `b66fb12e1b57013db750cd20a415e6a824958659` の辞書入力の観察箇所は次のとおりである。

```go
migemo/compact_dictionary_builder.go:23-24
23  columns := strings.Split(line, "\t")
24  key := columns[0]
```

この断片だけから、完全辞書の生成と読み込みが成功したとは判断しない。`yet-another-migemo-dict` の参照時 HEAD は `d2865ff6855f1cb9b1bc4489d66948d2f40ae8e5` である。これらの参照時コミットを、将来の依存バージョン固定の要求にはしていない。

過去のスモーク資料 `/tmp/opencode/goda-migemo-rpc.PyPRCy` の `main.go`、`probe.lua`、`cold-forward.log`、`cold-backward.log`、`warm.log` を読んだ。ログには前方が3行目、後方が1行目となる記録がある。呼び出し元が実証した Neovim 0.12.7 の限定的な事実として扱い、本作業での再実行結果には数えない。資料の Go プログラムは固定の辞書本文から辞書を作っており、実装、ローカルのコンパクト辞書の起動時読み込み、完全辞書の検証ではない。ログや資料の複製は成果物に含めない。

## introduced_decisions

- 分類の選定は [classification.yaml](classification.yaml) の各セルに記した。外部応答は Gherkin、確定と同期要求の状態安全性は Quint とした。所有関係の制約と一般的な証明の要求はないため Alloy と Lean は選定しなかった。
- 親の追加承認に基づき、単一の同期検索を有限の状態と入力分類で表した。`result` は成功と検出障害を区別する観測値である。内部アルゴリズム、正規表現の綴り、RPC メソッド名、辞書パス設定名は固定していない。
- `search_transition_checks` で直前状態を観測し、状態条件だけでは区別できない禁止遷移を検査した。新しい利用者向け動作の要求ではない。
- `setupWork` は確定経路で常に `None` とする仕様である。ビルドとダウンロードの遷移をモデルに置かないことが禁止の表現であり、実装がそれらを実行しない証明にはならない。

## unmodeled_interactions

- 文字列の対象判定、マジックモード、大小文字、方向と実際のプロセス状態の全組み合わせは Quint に含めない。Gherkin の具体例と実物での将来の受入検証に分ける。72例が全組み合わせを網羅するとはしない。
- 標準 Neovim の履歴、検索レジスタ、`n`、`N`、空の検索、`*`、`#` の内部実装はモデル化しない。同じ検索状態の標準 Neovim と比較する受入条件を Gherkin に置く。
- Go バイナリの生成、コンパクト辞書の生成と読み込み、実際の同期 RPC の実装はモデル検査に接続していない。未起動と起動済みは区別するが、起動や辞書処理の内部段階は抽象化する。
- 複数ウィンドウ間の同時操作、無応答中の割り込み、外部プロセスの複雑な障害回復はモデル化しない。同期要求が完了しない場合に有限時間で確定するという保証は置かない。
- 完全な辞書の生成と読み込み、および固定辞書から完全辞書への規模の増加による挙動は検査していない。完全辞書の生成と読み込みは必須受入検証の対象外である。

## formalization_rationale

全32件の4形式の選定理由は [classification.yaml](classification.yaml) の REQ-ID ごとのコメントにある。false の全セルに理由がある。Lean の既定 false を変える一般証明の必要性は、確定要求にない。

## 成果物の検査

次のコマンドを実行し、すべて終了コード `0` だった。

```sh
git diff --check
git diff --name-only
git diff --cached --name-only
git status --porcelain=v1 --untracked-files=all
```

追跡済みファイルとステージの差分は空だった。status の出力は本出力先の6ファイルの `??` だけだった。`git diff --check` だけでは未追跡ファイルの空白を検査しないため、別の読み取り専用のインライン検査でも6ファイルの末尾改行と行末空白を確認した。

同じインライン検査で、32件の要求と分類表の一致、40個の true セルの定義名と REQ-ID、24個の Gherkin 定義、trace からの相対リンク、許可した6パスとの完全一致、全祖先と成果物が symlink でないこと、基準 HEAD とブランチの不変を確認した。終了コードは `0`。出力は次のとおりである。

```text
FINAL_CONSISTENCY_OK requirements=32 true_cells=40 gherkin_definitions=24 quint_requirements=9
TRACE_LINKS_AND_DEFINITION_REQ_IDS_OK
WRITE_SCOPE_OK new_files=6 tracked_changes=0 staged_changes=0 symlinks=0
```

## 未実施事項と最終状態

- 仕様の構文解析、有限モデルのシミュレーション、有界検証、40セルの要求との意味の照合は完了した。
- 実装の受入テストは未実行である。ステップ定義、プラグイン実装、完全辞書の生成物は作っていない。
- 同期 RPC の無応答からの有限時間の回復、任意長の操作列の証明、実装とモデルの形式的な対応付けは検証していない。
- 確定要求の矛盾と未解決事項はない。仕様作成として `ready` であり、実装完了を意味しない。
- 変更対象は本出力先の要求一覧、分類表、本追跡表、Gherkin 2ファイル、Quint 1ファイルだけである。ステージ、コミット、push、Issue・PR 操作、TAKT 操作はしていない。
