Feature: ジャンプの公開操作と設定

  @REQ-001
  Scenario Outline: 開始コマンドは指定文字列を初期入力にする
    Given 通常モードでジャンプを開始できる
    When 利用者が <command> を実行する
    Then 表示される Input は <input> である

    Examples:
      | command                  | input     |
      | :GodaMigemoJump           | 空        |
      | :GodaMigemoJump toukyou   | toukyou   |

  @REQ-002
  Scenario: レジスタの内容を初期入力にする
    Given レジスタ z の内容が toukyou である
    When 利用者が :GodaMigemoJumpReg z を実行する
    Then 表示される Input は toukyou である

  @REQ-003
  Scenario: 式展開の結果を初期入力にする
    Given カーソル下の単語が toukyou である
    When 利用者が :GodaMigemoJumpExpand <cword> を実行する
    Then 表示される Input は toukyou である

  @REQ-004
  Scenario: 繰り返しは変換前の入力を再利用する
    Given 前のジャンプの Input が an である
    And その入力から得た Migemo の式は an とは異なる
    When 利用者が :GodaMigemoJumpRepeat を実行する
    Then 表示される Input は an である

  @REQ-005 @REQ-045
  Scenario Outline: Lua の jump は入力と繰り返しのオプションを受け付ける
    Given レジスタ z とカーソル下の単語と前のジャンプ入力は toukyou である
    When 利用者が require('goda_migemo').jump(<options>) を呼ぶ
    Then 表示される Input は toukyou である

    Examples:
      | options                         |
      | { input = "toukyou" }           |
      | { input = { reg = "z" } }       |
      | { input = { expand = "<cword>" } } |
      | { do_repeat = true }            |

  @REQ-046
  Scenario: Lua の公開操作名に pounce を使わない
    Given ジャンプ機能の公開 API 一覧がある
    When 利用者がジャンプの呼出方法を確認する
    Then 呼出方法は require('goda_migemo').jump(...) である
    And ジャンプの Lua 公開 API 名に pounce を含めない

  @REQ-015
  Scenario Outline: 三つのモードでジャンプを利用できる
    Given <mode> モードで同じウィンドウに選択できる Candidate がある
    When 利用者がその Candidate を選択する
    Then <outcome>

    Examples:
      | mode             | outcome                                    |
      | 通常             | カーソルが選択先へ移動する                  |
      | ビジュアル       | ビジュアル選択を選択先まで移動できる        |
      | オペレータ待機   | 待機している操作の移動先として選択先を使う  |

  @REQ-016
  Scenario: 既定の複数ウィンドウ探索は現在タブ内に限る
    Given 現在タブにウィンドウ A と B があり別タブに C がある
    And A と B と C はフォーカス可能である
    And A と B と C の可視行に一致がある
    And multi_window を指定していない
    When 利用者が A で通常モードのジャンプを開始する
    Then A と B の一致は探索対象である
    And C の一致は探索対象ではない

  @REQ-016 @REQ-049
  Scenario Outline: 複数ウィンドウ探索はフォーカス不能ウィンドウを除外する
    Given 現在タブにフォーカス可能なウィンドウ A と B がある
    And 現在タブのウィンドウ C はフォーカスできない
    And A と B と C の可視行には <method> の一致がある
    And multi_window は true である
    When 利用者が A の通常モードで <method> のジャンプ候補を求める
    Then A と B の一致だけが探索対象である
    And C の一致を Candidate にしない
    And C の一致に Label を表示しない

    Examples:
      | method |
      | Fuzzy  |
      | Migemo |

  @REQ-017 @REQ-045
  Scenario: 複数ウィンドウ探索を無効化できる
    Given 現在タブのウィンドウ A と B の可視行に一致がある
    When 利用者が A で require('goda_migemo').jump({ multi_window = false }) を呼ぶ
    Then A の一致だけが探索対象である

  @REQ-018
  Scenario: オペレータ待機中は複数ウィンドウ設定を使わない
    Given 現在タブのウィンドウ A と B の可視行に一致がある
    And multi_window は true である
    When 利用者が A のオペレータ待機モードでジャンプを開始する
    Then A の一致だけが探索対象である

  @REQ-019 @REQ-047 @REQ-045
  Scenario Outline: accept_keys の設定順に候補のラベルを付ける
    Given 順位1と順位2の Candidate がある
    And accept_keys の設定は <setting> である
    When ジャンプが候補を表示する
    Then 順位1の Label は <first> である
    And 順位2の Label は <second> である

    Examples:
      | setting                        | first | second |
      | 既定 JFKDLSAHGNUVRBYTMICEOXWPQZ | J     | F      |
      | Lua オプション XY              | X     | Y      |

  @REQ-020 @REQ-048 @REQ-011 @REQ-045
  Scenario Outline: 設定された最良候補キーを使える
    Given 最上位の Candidate A がある
    And accept_best_key は <setting> である
    When 利用者が <key> を入力する
    Then Candidate A が選択される

    Examples:
      | setting                 | key   |
      | 指定なし                | Enter |
      | Lua オプション <Tab>    | Tab   |

  @REQ-021
  Scenario: ジャンプ用のキーマップは自動作成されない
    Given ジャンプ用のキーマップを利用者が設定していない
    And 導入前の通常・ビジュアル・オペレータ待機モードのキーマップが分かっている
    When ジャンプ機能を含むプラグインを読み込む
    Then 各モードのキーマップは導入前と同じである

  @REQ-022
  Scenario: 利用者はキーマップの設定例を確認できる
    Given ジャンプ用のキーマップは自動作成されない
    When 利用者がプラグインの利用者向け文書を読む
    Then GodaMigemoJump と GodaMigemoJumpRepeat を使う設定例がある
    And 通常・ビジュアル・オペレータ待機モードで呼び出す設定例がある

  @REQ-042
  Scenario Outline: デバッグ無効で通常のジャンプを使える
    Given debug は <setting> である
    And 選択できる Candidate がある
    When 利用者がその Candidate を選択する
    Then 通常の候補選択としてその位置へ移動する
    And デバッグ表示を有効にしない

    Examples:
      | setting  |
      | 指定なし |
      | false    |

  @REQ-039
  Scenario Outline: ジャンプ導入は既存検索の動作を変更しない
    Given ジャンプ追加前と同じ辞書・バッファ・検索設定・初期位置を使う
    And <condition>
    And 追加前の検索結果と確定式と履歴と @/ と通知と表示が分かっている
    When 利用者が <direction><input> を既存の Enter で確定する
    Then 検索結果と確定式と履歴と @/ と通知と表示は追加前と同じである

    Examples:
      | condition                   | direction | input     |
      | Migemo 変換が成功する        | /         | toukyou   |
      | Migemo 変換が成功する        | ?         | toukyou   |
      | 入力が変換対象外である       | /         | abc       |
      | 入力が変換対象外である       | ?         | toukyou.* |
      | Migemo 変換が失敗する        | /         | toukyou   |
      | Migemo 変換が失敗する        | ?         | toukyou   |
