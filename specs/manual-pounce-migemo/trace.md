# ジャンプ仕様の出所と検証

## 出所と承認

- 入力種別: `text`。識別子: `pounce-migemo`。Issue はない。
- 承認済みの出所: ユーザーの自由入力で、機能2についてローカルの Pounce.nvim を参照した Go 移植と Migemo ジャンプが要求された。
- 要求と判断の正本: 呼び出し元が渡した承認済み共有理解。ユーザーは「この共有理解で形式仕様の作成に進む」を明示選択した。
- 入力由来の目的はジャンプ機能の Go 移植と Migemo 対応である。公開名、移植範囲、方式切替、失敗時の継続、順位、責務分担、対象外は共有理解で承認された判断である。
- 参照資料: ローカル `rlane/pounce.nvim` の `2e36399ac09b517770c459f1a123e6b4b4c1c171`。開始時の HEAD 一致と作業ツリー clean を確認した。参照コードは要求を新設する根拠ではなく、承認された「参照動作」を具体化する資料として用いる。
- 対象リポジトリの基点: `6f53cd0589cb33cc16af10f06cd74128172ff325`。出力先: `specs/manual-pounce-migemo`。
- 同一成果物の再開範囲は、親による確認で特定された参照公開動作の明記不足の補完である。フォーカス不能ウィンドウの除外、終了時のジャンプ表示消去、REQ-043 と044の区別を追補する。新しい要求判断や内部実装・一般的な状態復元の指定は追加しない。
- 原文、会話ログ、運用設定の複製は保存しない。

## 入口

- [確定要求と語彙](requirements.md)
- [分類と各形式の選定根拠](classification.yaml)

## 仕様生成前に定めた具体例と期待値

次表は仕様本文の生成前に確定要求から決めた期待値である。
検査用の有限集合と長さは業務上の制限ではない。
Gherkin の期待値はすべて、前提・操作・結果の意味の照合と構文解析に用いる。
ステップ定義による実装の受入実行は行わない。

| REQ-ID | 形式 | 前提と操作 | 期待値 |
|--------|------|------------|--------|
| REQ-001 | Gherkin | 公開開始コマンドに入力なし / `toukyou` を渡す | 初期 Input は空 / `toukyou` |
| REQ-002 | Gherkin | レジスタ z が `toukyou`、Reg z | 初期 Input は `toukyou` |
| REQ-003 | Gherkin | カーソル下の単語が `toukyou`、Expand `<cword>` | 初期 Input は `toukyou` |
| REQ-004 | Gherkin / Quint | 前の Input が `an`、繰り返す | 変換後の式ではなく `an` を再利用 |
| REQ-005 | Gherkin | Lua からジャンプを呼ぶ | require('goda_migemo').jump(...) を使える |
| REQ-006 | Gherkin | Input `htm`、可視行 `ht_mask` と `mth` | 前者の h,t,m が順序一致、後者は不一致 |
| REQ-007 | Gherkin | Input `fb`、行1 `fb`、行2 `foo_bar`、行3 `foobar`、起点(5,0) | 行1、行2の順。行3は最良得点の半分以下として除外 |
| REQ-008 | Gherkin | 同じ一致が可視行と画面外の行にある | 可視行の一致だけが候補 |
| REQ-009 | Gherkin | 非空の候補一覧 | 候補と選択用 Label が表示される |
| REQ-010 | Gherkin / Quint | 編集中で候補 A の Label を選ぶ | A に移動し Selected。更新と選択を同時に行い、直前になかった候補へ移動するのは違反 |
| REQ-011 | Gherkin / Quint | 順位1の候補 A が存在し最良キーを選ぶ | A に移動し Selected |
| REQ-012 | Gherkin / Quint | 複数回編集後、Origin で取消 | Cancelled かつウィンドウ・位置は Origin |
| REQ-013 | Gherkin / Quint | Input `東京` に Backspace / C-h | `東`。空なら空のまま。バイトの一部だけを削除するのは違反 |
| REQ-014 | Gherkin / Quint | 非空 Input に C-u | 空 Input |
| REQ-015 | Gherkin | 通常 / ビジュアル / オペレータ待機で候補選択 | 各モードの移動 / 選択 / 待機操作に使える |
| REQ-016 | Gherkin | フォーカス可能な現タブ A,B と別タブ C、既定設定 | 対象は A,B。C は対象外 |
| REQ-017 | Gherkin | 現タブ A,B、multi_window false、現在 A | 対象は A のみ |
| REQ-018 | Gherkin | 現タブ A,B、multi_window true、A でオペレータ待機 | 対象は A のみ |
| REQ-019 | Gherkin | accept_keys 指定なし | 既定値は JFKDLSAHGNUVRBYTMICEOXWPQZ |
| REQ-020 | Gherkin | accept_best_key 指定なし | Enter で最上位候補を選択 |
| REQ-021 | Gherkin | ジャンプ設定なしでプラグインを導入 | 通常・ビジュアル・オペレータ待機のキーマップを追加しない |
| REQ-022 | Gherkin | 利用者向け文書を確認 | 公開名を使うジャンプの設定例がある |
| REQ-023 | Gherkin / Quint | 初期・反復・編集の入力が対象 / 対象外 | 成功時は Migemo / Fuzzy。Quint は a,n,東,京,ドットの抽象入力、Gherkin は既存判定の具体例 |
| REQ-024 | Gherkin / Quint | 対象入力の変換が失敗 | エラー通知がある |
| REQ-025 | Gherkin / Quint | 対象入力 an の変換が失敗 | Input an を維持し Fuzzy で Editing を継続 |
| REQ-026 | Gherkin / Quint | 編集中の候補が空、文字を追加 | Input が更新され Editing を継続 |
| REQ-027 | Gherkin / Quint | 開始・文字追加・削除・消去・失敗・無視 | 候補選択以外では直前のウィンドウと位置を保存 |
| REQ-028 | Gherkin | 同じ行の東京と、東・京が別行の箇所 | 同じ行の一致だけが候補 |
| REQ-029 | Gherkin | 行 `前東京後` の東京を選択 | 列3の東へ移動。末尾の京へは移動しない |
| REQ-030 | Gherkin / Alloy | 同じバッファ位置が2ウィンドウに存在 | Candidate は1件。0件と2件は不許可。異なる位置なら2件を許す |
| REQ-031 | Gherkin | Origin と他の一致がある | Origin と同じバッファ位置は最後 |
| REQ-032 | Gherkin | 起点 A(10,6)、A 内に同距離候補と他窓の候補 | 現在窓優先。A 内は行距離、列距離、行、列の昇順 |
| REQ-033 | Gherkin | タブ順 A,B,C、B 内に(2,3),(1,0),(2,0) | B(1,0),B(2,0),B(2,3),C の順 |
| REQ-034 | Gherkin | 日本語行 `前東京後` の候補 | 有効な UTF-8 境界の列3。列4,5は不許可 |
| REQ-035 | Alloy | FuzzyMatch と FuzzyRank の担当を照会 | 各々 Go ちょうど1主体。担当なし・Neovim・両方は不許可 |
| REQ-036 | Alloy | MigemoConvert の担当を照会 | Go ちょうど1主体。担当なし・Neovim・両方は不許可 |
| REQ-037 | Alloy | VimRegexPositions の担当を照会 | Neovim ちょうど1主体。担当なし・Go・両方は不許可 |
| REQ-038 | Alloy | EditorOperations の担当を照会 | Neovim ちょうど1主体。担当なし・Go・両方は不許可 |
| REQ-039 | Gherkin | ジャンプ導入前後で / と ? の成功・対象外・失敗を比較 | 既存検索の確定、移動、通知、履歴、@/、表示の動作が同じ |
| REQ-040 | Gherkin / Quint | 履歴が既存値、選択 / 取消 / 編集 | 検索履歴に書込みなし |
| REQ-041 | Gherkin / Quint | @/ が既存値、選択 / 取消 / 編集 | @/ に書込みなし |
| REQ-042 | Gherkin | debug 指定なし / false で開始 | debug 無効の通常のジャンプ。出力形式の完全一致は対象外 |
| REQ-043 | Gherkin / Quint | Input 東 に通常文字 京 を入力 / 未割当 C-b を入力 | 京なら Input 東京。無視対象の C-b は追加しない |
| REQ-044 | Gherkin / Quint | 未割当 C-b を入力 | Input とカーソル位置を変更しない |
| REQ-045 | Gherkin | Lua の jump に入力・繰り返し・公開設定を渡す | 指定したオプションが反映される |
| REQ-046 | Gherkin | Lua の公開 API 名を確認 | pounce を含まない |
| REQ-047 | Gherkin | 順位1,2に accept_keys XY | Label は X,Y |
| REQ-048 | Gherkin | accept_best_key を Tab に指定して Tab 入力 | 最上位候補を選択 |
| REQ-049 | Gherkin | 現タブ A,B はフォーカス可能、C は不能。複数ウィンドウで Fuzzy / Migemo の候補を求める | A,B だけを対象とし、C に候補と Label を表示しない |
| REQ-050 | Gherkin | 複数窓にジャンプ表示がある Fuzzy / Migemo で Label選択 / 最良選択 / Escape | 選択または取消後、そのジャンプの候補ラベル・強調表示・入力プロンプトは残らない |

## 生成形式とスキル

`output_dir = specs/manual-pounce-migemo` をパイプライン全体で使用した。
SkillPort の `spec/requirements-to-specs` は、承認済みの `specs/manual-<識別子>` を受け付ける指示であることを読み込み時に確認した。

| スキル | 対象と生成先 |
|--------|--------------|
| `spec/gherkin-scenario-writing` | Gherkin が true の46要求。[公開操作](gherkin/public.feature)、[入力](gherkin/input.feature)、[候補](gherkin/candidates.feature) |
| `spec/quint-modeling` | Quint が true の15要求。[jump](quint/jump.qnt) |
| `spec/alloy6` | REQ-030、035、036、037、038。[candidates](alloy/candidates.als)、[responsibilities](alloy/responsibilities.als) |

Lean は全要求で false である。一般的な証明を必要とする承認済み要求はないため、スキル読み込み・生成・検証を行わない。
各形式の選定理由は [classification.yaml](classification.yaml) の要求別コメントに示す。

## Trace matrix

表内の定義名に付いた REQ-ID と、前掲の具体例・期待値を照合した。
全50要求、66個の true セルについて、指定形式の定義が存在する。
「一致」は後述の検査範囲内の意味の一致を指す。実装の受入合格を意味しない。
`—` は分類が false のセルだけに使う。

| REQ-ID | Gherkin の Scenario | Quint の定義 | Alloy の定義 | Lean | 判定 |
|--------|--------------------|--------------|--------------|------|------|
| REQ-001 | [開始コマンドは指定文字列を初期入力にする](gherkin/public.feature) | — | — | — | 一致 |
| REQ-002 | [レジスタの内容を初期入力にする](gherkin/public.feature) | — | — | — | 一致 |
| REQ-003 | [式展開の結果を初期入力にする](gherkin/public.feature) | — | — | — | 一致 |
| REQ-004 | [繰り返しは変換前の入力を再利用する](gherkin/public.feature) | [repeat、repeatContract](quint/jump.qnt) | — | — | 一致 |
| REQ-005 | [Lua の jump は入力と繰り返しのオプションを受け付ける](gherkin/public.feature) | — | — | — | 一致 |
| REQ-006 | [ファジー照合は入力文字の順序を保つ](gherkin/candidates.feature) | — | — | — | 一致 |
| REQ-007 | [ファジー順位は参照動作の得点と除外を反映する](gherkin/candidates.feature) | — | — | — | 一致 |
| REQ-008 | [画面外の一致を候補にしない](gherkin/candidates.feature) | — | — | — | 一致 |
| REQ-009 | [候補と選択できるラベルを表示する](gherkin/candidates.feature) | — | — | — | 一致 |
| REQ-010 | [表示中のラベルでその候補を選択する](gherkin/input.feature) | [selectLabel、labelContract](quint/jump.qnt) | — | — | 一致 |
| REQ-011 | [最良候補キーは最上位を選択する](gherkin/input.feature) | [acceptBest、bestContract](quint/jump.qnt) | — | — | 一致 |
| REQ-012 | [取消は開始時のウィンドウと位置を維持する](gherkin/input.feature) | [cancel、cancelContract、originHeld](quint/jump.qnt) | — | — | 一致 |
| REQ-013 | [末尾の日本語を一文字単位で削除する](gherkin/input.feature) | [backspace、deletionContract、wholeCharacters](quint/jump.qnt) | — | — | 一致 |
| REQ-014 | [全消去後も方式判定を更新する](gherkin/input.feature) | [clear、clearContract](quint/jump.qnt) | — | — | 一致 |
| REQ-015 | [三つのモードでジャンプを利用できる](gherkin/public.feature) | — | — | — | 一致 |
| REQ-016 | [既定の複数ウィンドウ探索は現在タブ内に限る、複数ウィンドウ探索はフォーカス不能ウィンドウを除外する](gherkin/public.feature) | — | — | — | 一致 |
| REQ-017 | [複数ウィンドウ探索を無効化できる](gherkin/public.feature) | — | — | — | 一致 |
| REQ-018 | [オペレータ待機中は複数ウィンドウ設定を使わない](gherkin/public.feature) | — | — | — | 一致 |
| REQ-019 | [accept_keys の設定順に候補のラベルを付ける](gherkin/public.feature) | — | — | — | 一致 |
| REQ-020 | [設定された最良候補キーを使える](gherkin/public.feature) | — | — | — | 一致 |
| REQ-021 | [ジャンプ用のキーマップは自動作成されない](gherkin/public.feature) | — | — | — | 一致 |
| REQ-022 | [利用者はキーマップの設定例を確認できる](gherkin/public.feature) | — | — | — | 一致 |
| REQ-023 | [既存検索と同じ判定で検索方式を選ぶ、入力源によらず同じ方式判定を行う、編集によって Migemo から Fuzzy に切り替わる、削除によって Fuzzy から Migemo に戻る、全消去後も方式判定を更新する](gherkin/input.feature) | [update、start、repeat、appendCharacter、backspace、clear、methodContract](quint/jump.qnt) | — | — | 一致 |
| REQ-024 | [Migemo 変換失敗をエラー通知する](gherkin/input.feature) | [update、failureContract](quint/jump.qnt) | — | — | 一致 |
| REQ-025 | [変換失敗後は変換前の入力でファジー検索を続ける](gherkin/input.feature) | [update、failureContract](quint/jump.qnt) | — | — | 一致 |
| REQ-026 | [候補がなくても入力文字を追加できる](gherkin/input.feature) | [appendCharacter、appendContract](quint/jump.qnt) | — | — | 一致 |
| REQ-027 | [候補選択以外の入力更新では移動しない](gherkin/input.feature) | [noUnselectedMove、originHeld](quint/jump.qnt) | — | — | 一致 |
| REQ-028 | [Migemo の一致は行をまたがない](gherkin/candidates.feature) | — | — | — | 一致 |
| REQ-029 | [日本語の一致先頭の文字境界へ移動する](gherkin/candidates.feature) | — | — | — | 一致 |
| REQ-030 | [同じバッファ位置にラベルを重複させない、異なるバッファ位置を一候補にまとめない](gherkin/candidates.feature) | — | [CandidateEquivalence、SamePositionOneCandidate、MissingCandidate、DuplicateCandidates、DifferentPositionsTwoCandidates、MixedBuffers](alloy/candidates.als) | — | 一致 |
| REQ-031 | [Migemo は起点を最後にして指定された順に並べる](gherkin/candidates.feature) | — | — | — | 一致 |
| REQ-032 | [Migemo は起点を最後にして指定された順に並べる](gherkin/candidates.feature) | — | — | — | 一致 |
| REQ-033 | [Migemo は起点を最後にして指定された順に並べる](gherkin/candidates.feature) | — | — | — | 一致 |
| REQ-034 | [日本語の一致先頭の文字境界へ移動する](gherkin/candidates.feature) | — | — | — | 一致 |
| REQ-035 | — | — | [FuzzyInGo、FuzzyCorrect、FuzzyMissing、FuzzyBoth、FuzzyWrong](alloy/responsibilities.als) | — | 一致 |
| REQ-036 | — | — | [MigemoInGo、MigemoCorrect、MigemoMissing、MigemoBoth、MigemoWrong](alloy/responsibilities.als) | — | 一致 |
| REQ-037 | — | — | [RegexInNeovim、RegexCorrect、RegexMissing、RegexBoth、RegexWrong](alloy/responsibilities.als) | — | 一致 |
| REQ-038 | — | — | [EditorInNeovim、EditorCorrect、EditorMissing、EditorBoth、EditorWrong](alloy/responsibilities.als) | — | 一致 |
| REQ-039 | [ジャンプ導入は既存検索の動作を変更しない](gherkin/public.feature) | — | — | — | 一致 |
| REQ-040 | [ジャンプは検索履歴と検索レジスタを変更しない](gherkin/input.feature) | [historyPreserved](quint/jump.qnt) | — | — | 一致 |
| REQ-041 | [ジャンプは検索履歴と検索レジスタを変更しない](gherkin/input.feature) | [registerPreserved](quint/jump.qnt) | — | — | 一致 |
| REQ-042 | [デバッグ無効で通常のジャンプを使える](gherkin/public.feature) | — | — | — | 一致 |
| REQ-043 | [未割当の入力文字を末尾に追加する、候補がなくても入力文字を追加できる、未割当の制御文字は入力を変更しない](gherkin/input.feature) | [appendCharacter、appendContract、wholeCharacters](quint/jump.qnt) | — | — | 一致 |
| REQ-044 | [未割当の制御文字は入力を変更しない](gherkin/input.feature) | [ignoreControl、ignoreContract](quint/jump.qnt) | — | — | 一致 |
| REQ-045 | [Lua の jump は入力と繰り返しのオプションを受け付ける、複数ウィンドウ探索を無効化できる、accept_keys の設定順に候補のラベルを付ける、設定された最良候補キーを使える](gherkin/public.feature) | — | — | — | 一致 |
| REQ-046 | [Lua の公開操作名に pounce を使わない](gherkin/public.feature) | — | — | — | 一致 |
| REQ-047 | [accept_keys の設定順に候補のラベルを付ける](gherkin/public.feature) | — | — | — | 一致 |
| REQ-048 | [設定された最良候補キーを使える](gherkin/public.feature) | — | — | — | 一致 |
| REQ-049 | [複数ウィンドウ探索はフォーカス不能ウィンドウを除外する](gherkin/public.feature) | — | — | — | 一致 |
| REQ-050 | [選択または取消後にジャンプの表示を残さない](gherkin/input.feature) | — | — | — | 一致 |

## 実行コマンドと結果

コマンドは対象リポジトリのルートで実行した。
以下の `V` は検証用スクリプト、`O` は承認済み出力先である。

```sh
V=/home/masano/.ghq/neptune/srv/git/make-world/dotfiles/dot.skillport/skills/spec/requirements-to-specs/scripts/verify.sh
O=specs/manual-pounce-migemo
```

### Gherkin

```sh
bash "$V" gherkin parse "$O/gherkin/public.feature"
bash "$V" gherkin parse "$O/gherkin/input.feature"
bash "$V" gherkin parse "$O/gherkin/candidates.feature"
```

各コマンドの終了コードは0。公式パーサーで構文解析し、Examples を展開した。
明記不足の補完後は変更された public.feature と input.feature の2コマンドだけを再実行した。
candidates.feature は変更せず、下記のハッシュ照合により前回の結果を再利用する。

| ファイル | 展開後 Scenario 数 | 実測と意味の照合 |
|----------|-------------------|------------------|
| public.feature | 32 | 既存の30例と、Fuzzy / Migemo のフォーカス不能ウィンドウ除外2例が前掲期待値と一致 |
| input.feature | 49 | 既存の43例と、Fuzzy / Migemo のLabel選択・最良選択・取消後の表示消去6例が前掲期待値と一致。REQ-043/044 の制御文字除外も明示 |
| candidates.feature | 9 | ファジー得点、可視範囲、単一行、文字境界、同値類、11候補の順位が前掲期待値と一致 |

全90件で When に相当する Action は1件だった。
この結果は Gherkin が true の46要求すべてに適用する。要求別の対応先は matrix に示した。
否定例では、画面外・行またぎ・逆順の不一致、重複候補、対象外判定、失敗時の継続、選択前の移動禁止、フォーカス不能ウィンドウの候補除外、終了後の表示残存禁止を照合した。
再実行の標準出力をJSONとして読取り、REQ-049の2方式とREQ-050の6組合せが欠けず、それぞれの期待するThenに一致することを検査した。REQ-043/044はC-bを末尾に追加しない期待値とも一致した。各検査の終了コードは0だった。
ステップ定義と対象実装は実行していない。受入テストは未実行であり、終了コードは付与しない。

REQ-023 の既存判定との照合は、実 Neovim に `goda_migemo.input` を読み込み、前掲12入力について返り値の有無を期待値と比較した。12/12一致、終了コード0。
この限定確認は全テストスイートの実行ではない。

### 変更していない仕様の検証結果の再利用

再開時と補完後のSHA-256が次の値で一致することを確認した。照合の終了コードは0。
Quint・Alloyの仕様本文と既存の検証条件は変更していないため、下記の既存コマンド・結果・探索範囲をそのまま再利用し、今回の再開では実行していない。
REQ-043の明確化も、通常文字のappendCharacterと制御文字のignoreControlを区別する既存モデルの意味を変更しない。
REQ-049/050はエディタ境界のGherkin契約であり、この既存モデルがフォーカス判定や描画消去を検証したとは扱わない。

```sh
sha256sum specs/manual-pounce-migemo/quint/jump.qnt specs/manual-pounce-migemo/alloy/candidates.als specs/manual-pounce-migemo/alloy/responsibilities.als
sha256sum specs/manual-pounce-migemo/gherkin/candidates.feature
```

| ファイル | 再開時と補完後で一致するSHA-256 |
|----------|-------------------------------|
| quint/jump.qnt | `08af1c223c075240ea6796435c0886ff1a32809a96a73d199c9d6f48fc5495a7` |
| alloy/candidates.als | `fe72bea534f2b9a8a79fd6496e83924eeeee582bd22263e9e7ff4044b5826e06` |
| alloy/responsibilities.als | `de489629111e8babd877f5ba950d24266798f271a2ce46fc1703fb5246e992a1` |
| gherkin/candidates.feature | `1e460382b576fce203a284e405c24dcf7b5cc08ad398b13f8566b25fe1714122` |

### Quint

```sh
bash "$V" quint typecheck "$O/quint/jump.qnt"
bash "$V" quint run "$O/quint/jump.qnt" \
  --invariant=allInvariants \
  --witnesses started repeated appended deleted cleared labelSelected bestSelected cancelled ignored emptyEdited japaneseDeleted conversionFailed migemoUsed switchedToFuzzy switchedToMigemo \
  --max-steps=6 --max-samples=1000 --seed=42 --verbosity=1
bash "$V" quint verify "$O/quint/jump.qnt" \
  --invariant=allInvariants --max-steps=6
```

型検査、シミュレーション、有界検証は各々終了コード0。
シミュレーションは1000試行で違反なし。有界検証は Apalache 0.62.1 で `NoError`、深さ6まで反例なし、deadlock なし。
深さ6は、開始、空候補からの編集、削除、選択、繰り返し、取消の6遷移を含めるために選んだ。
初期入力は6種類、追加文字は `a,n,東,京,.`、候補はウィンドウとバッファを区別した3位置の部分集合である。
入力長の製品上の上限は設けていない。探索深さを超える操作列についての証明ではない。

| REQ-ID | 独立に照合する観測条件 | witness の実測回数 / 1000 | 実測 |
|--------|------------------------|---------------------------|------|
| REQ-004 | repeatContract が直前の lastInput と比較 | repeated 712 | 期待値と一致 |
| REQ-010 | labelContract が直前の Editing と候補所属を検査 | labelSelected 120 | 期待値と一致 |
| REQ-011 | bestContract が直前の非空候補と入力順位を比較 | bestSelected 184 | 期待値と一致 |
| REQ-012 | cancelContract が直前 Origin と位置保存を比較 | cancelled 581 | 期待値と一致 |
| REQ-013 | deletionContract と wholeCharacters が元列の一文字短い接頭列を照合 | deleted 555、japaneseDeleted 34 | 期待値と一致 |
| REQ-014 | clearContract が空リストを検査 | cleared 562 | 期待値と一致 |
| REQ-023 | methodContract が a,n の非空列と失敗の有無を再判定 | started 663、repeated 712、appended 530、deleted 555、cleared 562、migemoUsed 262、switchedToFuzzy 173、switchedToMigemo 262 | 期待値と一致 |
| REQ-024 | failureContract が対象入力の失敗時の notice を検査 | conversionFailed 273 | 期待値と一致 |
| REQ-025 | methodContract と failureContract が Fuzzy・Editing・変換前 Input 保存を照合 | conversionFailed 273 | 期待値と一致 |
| REQ-026 | appendContract が空候補の場合も更新後 Editing と入力増加を検査 | emptyEdited 424 | 期待値と一致 |
| REQ-027 | noUnselectedMove と originHeld が直前 cursor と Origin を比較 | 全9操作が到達 | 期待値と一致 |
| REQ-040 | historyPreserved が直前履歴と初期履歴を比較 | 全9操作が到達 | 期待値と一致 |
| REQ-041 | registerPreserved が直前 @/ と初期 @/ を比較 | 全9操作が到達 | 期待値と一致 |
| REQ-043 | appendContract と wholeCharacters が一文字追加と元接頭列を比較 | appended 530 | 期待値と一致 |
| REQ-044 | ignoreContract が直前 Session 全体と比較 | ignored 538 | 期待値と一致 |

全行について同じ `allInvariants` をシミュレーションと有界検証に使用した。
`before` は実際の `step` 直前の値を保存する観測専用変数である。ガードと更新からは参照しない。
特に REQ-010/011 は、遷移後の候補だけを検査していない。
候補を同じ遷移で追加して直前にはなかった候補を選ぶ誤りは、`before.candidates` との照合で違反となる。
検査式は [jump.qnt](quint/jump.qnt) 内にあり、同じ init・step を検査できる。一時モジュールと検査用コピーは作成していない。

初回シミュレーション呼出しは witness 名をカンマ区切りにしたため引数エラー QNT501、終了コード1だった。
上記のスペース区切りで再実行し成功した。要求、モデル、不変条件、探索深さを弱める修正は行っていない。
補助言語資料の `quint-lang` は SkillPort に存在しなかった。必須の `spec/quint-modeling` は読み込み済みであり、リスト操作の構文資料は Context7 で確認した。

### Alloy

```sh
bash "$V" alloy commands "$O/alloy/candidates.als"
bash "$V" alloy exec "$O/alloy/candidates.als" -c '*'
bash "$V" alloy commands "$O/alloy/responsibilities.als"
bash "$V" alloy exec "$O/alloy/responsibilities.als" -c '*'
```

4コマンドとも終了コード0。列挙した全21個の run と receipt JSON の名前を照合した。
SAT は `solution` あり、UNSAT は `solution` なしとして確認した。
ソルバーは `sat4j`、整数ビット幅は4。構造モデルであり時間の探索はない。

| REQ-ID | command 名 | 期待値 | 実測 |
|--------|------------|--------|------|
| REQ-030 | SamePositionOneCandidate | SAT | SAT |
| REQ-030 | MissingCandidate | UNSAT | UNSAT |
| REQ-030 | DuplicateCandidates | UNSAT | UNSAT |
| REQ-030 | DifferentPositionsTwoCandidates | SAT | SAT |
| REQ-030 | MixedBuffers | UNSAT | UNSAT |
| REQ-035 | FuzzyCorrect | SAT | SAT |
| REQ-035 | FuzzyMissing | UNSAT | UNSAT |
| REQ-035 | FuzzyBoth | UNSAT | UNSAT |
| REQ-035 | FuzzyWrong | UNSAT | UNSAT |
| REQ-036 | MigemoCorrect | SAT | SAT |
| REQ-036 | MigemoMissing | UNSAT | UNSAT |
| REQ-036 | MigemoBoth | UNSAT | UNSAT |
| REQ-036 | MigemoWrong | UNSAT | UNSAT |
| REQ-037 | RegexCorrect | SAT | SAT |
| REQ-037 | RegexMissing | UNSAT | UNSAT |
| REQ-037 | RegexBoth | UNSAT | UNSAT |
| REQ-037 | RegexWrong | UNSAT | UNSAT |
| REQ-038 | EditorCorrect | SAT | SAT |
| REQ-038 | EditorMissing | UNSAT | UNSAT |
| REQ-038 | EditorBoth | UNSAT | UNSAT |
| REQ-038 | EditorWrong | UNSAT | UNSAT |

REQ-030 の範囲は Hit ちょうど2、Window ちょうど2、Row ちょうど1、Col ちょうど2、Candidate 上限4。
Buffer は通常ちょうど1、MixedBuffers ではちょうど2とした。
候補の下限0件と上限違反2件の両方を許す範囲で、正例と負例を別々に検査した。
別列の正例も SAT であり、同一バッファの全一致を誤って一候補にまとめる制約ではない。
REQ-035から038は責務5個と実行主体2個が必ず存在し、担当関係は宣言上 set として0件・2件・逆の主体を表現可能にした上で、要求の fact により禁止した。
assert の check は設けず、許可例と上下限違反を独立した run 述語で直接検索したため、UNSAT の check に対する mutation check は該当しない。
これらは指定した有限範囲の結果であり、実装の担当分担を自動検査した結果ではない。

## 形式間の整合性確認

| 確認項目 | 判定と根拠 |
|----------|------------|
| 語彙 | Input、Editing、Selected、Cancelled、Origin、Position、Hit、Candidate、Go、Neovim を要求と定義で共用。Quint の candidates は同値類構成後の Position 集合、Alloy はその前の Hit と同値類を表す |
| 終端性 | Selected と Cancelled は一つのジャンプの終端であり、Gherkinではそのジャンプの候補ラベル・強調表示・入力プロンプトを残さない。Quintは描画を抽象化し、終端から新しい start / repeat で別セッションを開始する |
| ガード | Label と最良候補の成功例は直前候補を必要とする。空候補は編集を禁止しない。失敗は取消・確定ではなく Editing の更新。複数ウィンドウ探索は現在タブ内かつフォーカス可能な窓だけ。REQ-043の末尾追加からREQ-044の無視対象制御文字を除く |
| 多重度 | Gherkin の一位置一候補と Alloy の Hit 同値類が一致。異なる列と異なるバッファを同値類に混ぜない |
| 対称性 | Gherkin の取消・失敗・編集・選択・繰り返しに対応する Quint 操作の witness は全て非0。通知・方式切替・日本語削除にも witness がある |
| 適合性 | ウィンドウ・バッファ・行・列を区別する。件数だけへの置換はしない。Quint の深さと Alloy の上下限違反を表現できる個体数を明記し、範囲外の証明とは区別 |

単一形式だけの要求についても、前掲期待値と展開後 Scenario または責務関係を照合した。
公開名、方式の許可・拒否、順位、UTF-8 境界、対象外の行・タブ・フォーカス不能ウィンドウの取り違え、終了後の表示残存は認めなかった。
要求間の矛盾と未解決事項はない。

## モデル化で導入した判断

以下は要求の追加や実装方式の決定ではなく、検査の表現と範囲を決めた判断である。

- Gherkin を外部契約、Quint を制御遷移、Alloy を候補の同値類と責務関係に使う。分類の根拠は要求別に記録した。
- Quint の Input は Unicode 文字のリストで表し、UTF-8 バイト列の実装を抽象化した。無効なバイト列を誤って許可する製品仕様ではない。
- 初期入力の解決、判定、変換結果、候補取得を一回の入力更新として抽象化した。RPC と描画の内部手順はモデル化しない。
- Quint は5文字の入力領域と3位置を使う。実際のパーサー、得点計算、正規表現、ウィンドウ列挙の結果を入力として抽象化し、それら自体の仕様は Gherkin に残した。
- Quint の3位置の順位は検査用入力として First、Second、Origin に固定した。Migemo と Fuzzy の実際の順位をこの固定順へ変更する判断ではない。
- 直前状態の観測値を同じ仕様に置き、ガードを呼び出さない観測条件で遷移を検査した。出力先外の検査用ファイルは作らない。
- Alloy の Hit は照合・順位による抽出後の一致とした。候補にならない低得点一致まで必ず表示するという要求は追加していない。

## 形式モデル化していない組合せ

- 方式切替とファジーの実得点計算、Migemo の Vim 正規表現、可視行・タブ・フォーカス可否・モード別の対象抽出、終了時の描画消去を一つの状態モデルには結合していない。エディタ境界と照合関数を有限の制御モデルから分離するためであり、Gherkin の契約と実装時の既存 Go・ヘッドレス Neovim の検証対象に残す。
- 複数ウィンドウでの重複排除と順位付けの結合、ビジュアル選択・待機操作・UTF-8 バイト列との結合は、Quint と Alloy の直積としては探索していない。Gherkin の具体例と共有理解の順位規則を正本とし、モデルから新しい代表ウィンドウ選択規則を導入しない。
- RPC 中のバッファ変更、ウィンドウ消滅、並行する別操作のスケジューリングは承認済みの振る舞い指定がないためモデル化していない。新しい失敗時ポリシーは決めていない。

## 調査した現行コードと解釈

以下は要求の追加ではなく、既存検索の観察事実である。
参照した設計文書はプロジェクトの `AGENTS.md` と `README.md`、関連テストは `tests/unit.lua`、`tests/search.lua`、`tests/run.sh`、`cmd/goda-migemo/main_test.go` である。
既存の別案件の specs は更新していない。

主張: 入力判定は `word_pattern` に一致した場合に入力本体を返す。

```lua
lua/goda_migemo/input.lua#L16-L18
16  if word_pattern:match_str(line) ~= nil then
17    return line, case
18  end
```

解釈: REQ-023 の「同じ判定」の照合先はこの既存モジュールである。
12入力の限定実行で仕様例の対象・対象外を確認した。

主張: 既存変換の失敗分岐は ERROR 通知を予約する。

```lua
lua/goda_migemo/init.lua#L34-L38
34  if not ok then
35    vim.schedule(function()
36      vim.notify("goda-migemo: " .. tostring(err), vim.log.levels.ERROR)
37    end)
38  end
```

解釈: REQ-024 はこのエラー通知の扱いを引き継ぐ。
既存検索の失敗後の標準確定をジャンプへ持ち込むのではなく、REQ-025 の承認済み判断に従って Fuzzy で続ける。

主張: 検索の Enter は変換成功時とそれ以外で確定経路を選ぶ。

```lua
plugin/goda_migemo.lua#L79-L89
79  vim.keymap.set("c", "<CR>", function()
80    if converted ~= nil then
81      local success = converted
82      converted = nil
83      return success and accept or enter
84    end
85    local kind = vim.fn.getcmdtype()
86    if kind ~= "/" and kind ~= "?" then
87      return enter
88    end
89    return confirm .. "<CR>"
```

解釈: ジャンプはこの既存検索経路の契約を変えない。REQ-039 は実装後の回帰確認を要求する。

REQ-006/007 の参照観察では固定リビジョンの matcher を Neovim から読み、`fb` に対して `fb` は位置1,2・得点2.6、`foo_bar` は位置1,5・得点1.3、`foobar` は位置1,4・得点0.6、`barfoo` は不一致を確認した。`htm` と `ht_mask` は位置1,2,4・得点2.5だった。終了コード0。
この実行は参照先の観察であり、Go 移植の実装テストではない。

主張: 参照先 Pounce.nvim は現在ウィンドウに0.5を加え、行差・列差で得点を補正する。

```lua
rlane/pounce.nvim: lua/pounce.lua#L114-L126
114  local score = 0.5 -- bonus for current window
115  if delta_line == 0 then
116    score = score + 1.0
117  end
118  score = score - math.abs(delta_line) * 1e-3
119  if delta_line < 0 then
120    score = score - 0.5e-3
121  end
122  score = score - math.abs(delta_col) * 1e-6
123  if delta_col < 0 then
124    score = score - 0.5e-6
125  end
126  return score
```

解釈: REQ-007 の行5を起点とする具体例では、補正後の得点は安定化の微小項を除いて3.0955、1.7965、1.0975となる。

主張: 参照先の候補除外は、最良得点の半分を厳密に超える候補を残す。

```lua
rlane/pounce.nvim: lua/pounce/matcher.lua#L49-L54
49  local filtered_hits = {}
50  for _, hit in ipairs(hits) do
51    if hit.score > best_score / 2 then
52      table.insert(filtered_hits, hit)
53    end
54  end
```

解釈: 上記の具体例は最初の2候補を残し、3番目を除外する。
Migemo の順位はこのファジー用の補正ではなく、REQ-031から033の承認済み規則に従う。

主張: 固定リビジョンの参照先は、ウィンドウ一覧からフォーカスできるウィンドウだけを残す。

```lua
rlane/pounce.nvim: lua/pounce.lua#L95-L103
95  local filtered_wins = {}
96  for _, win in ipairs(wins) do
97    -- Ignore windows we can't switch to (like Telescope).
98    if vim.api.nvim_win_get_config(win).focusable then
99      table.insert(filtered_wins, win)
100   end
101 end
102 return filtered_wins
103 end
```

解釈: REQ-016/049は承認済み参照動作の対象範囲を明示する。内部の列挙方法やAPI呼出しを実装要件として指定しない。

主張: 参照先は入力処理の終了後に対象の表示名前空間と入力プロンプトを消去する。

```lua
rlane/pounce.nvim: lua/pounce.lua#L373-L376
373 for _, win in ipairs(windows) do
374   vim.api.nvim_buf_clear_namespace(vim.api.nvim_win_get_buf(win), ns, 0, -1)
375 end
376 vim.api.nvim_echo({}, false, {})
```

解釈: REQ-050は選択・取消後に、そのジャンプの候補ラベル・強調表示・入力プロンプトを残さないという観察可能な契約だけを明示する。名前空間の使い方、コマンド行の高さ、一般的な状態復元は要求しない。

## 完了範囲

読取り専用の静的監査で、REQ-ID の連番、4列の分類、false セルの根拠、66個の true セルの定義名と直前の REQ-ID、相対リンクの解決を検査した。全項目が一致し、終了コード0だった。
全ファイルと祖先の symlink 不在、許可された9ファイル以外の差分不在、ステージ済み・追跡済み差分不在、HEAD 不変も検査した。終了コード0だった。
Alloy の最終 receipt は、期待する5件と16件の command 名の集合と SAT/UNSAT を読取り専用の JSON 検査でも照合した。両方とも終了コード0だった。

確定要求は50件。必要な形式の定義、機械検査、要求との意味の照合は記載範囲で完了した。
生成物は requirements.md、classification.yaml、trace.md、Gherkin 3件、Quint 1件、Alloy 2件の計9ファイルだけである。
開始時と終了時の HEAD は同一であり、ステージ済み差分と追跡済みファイルの変更はない。
実装、新しいテスト基盤、全テストスイート、TAKT 操作、ブランチ切替、ステージ・コミット・push、Issue・PR 操作は実施していない。
