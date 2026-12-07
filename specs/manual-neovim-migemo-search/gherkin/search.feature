Feature: Neovim の標準コマンドラインからの Migemo 検索
  変換するのは Enter 確定時だけである。
  各例は独立した検索であり、標準検索との比較には同じオプションと検索状態を用いる。

  Background:
    Given Neovim 0.12 以降と実際の Go・goda.vim・gomigemo を使う
    And 固定辞書は「とうきょう」に対応する「東京」を含む
    And セットアップ済みで Migemo 確定操作が利用できる

  @REQ-001 @REQ-002 @REQ-003 @REQ-028 @REQ-032
  Scenario Outline: 未起動と起動済みの双方で指定方向の東京へ移動する
    Given バッファの1行目は「東京」、2行目は「開始」、3行目は「東京」である
    And カーソルは2行目にあり検索の折り返しは無効である
    And Go プロセスは <process> である
    When <direction> の検索欄「toukyou」を Enter で Migemo 確定する
    Then カーソルは <line> 行目の「東京」に移動する

    Examples:
      | process | direction | line |
      | Stopped | /         | 3    |
      | Stopped | ?         | 1    |
      | Started | /         | 3    |
      | Started | ?         | 1    |

  @REQ-004 @REQ-008
  Scenario Outline: マジックモードと先頭マジック指定に依存せず東京を検索する
    Given オプションは <mode> である
    And 前方に「東京」がある
    When / の検索欄「<input>」を Enter で Migemo 確定する
    Then Converted は前方の「東京」に一致する

    Examples:
      | mode    | input     |
      | magic   | toukyou   |
      | nomagic | toukyou   |
      | magic   | \vtoukyou |
      | nomagic | \vtoukyou |
      | magic   | \mtoukyou |
      | nomagic | \mtoukyou |
      | magic   | \Mtoukyou |
      | nomagic | \Mtoukyou |
      | magic   | \Vtoukyou |
      | nomagic | \Vtoukyou |

  @REQ-005 @REQ-006
  Scenario Outline: 入力中は Original のままで incsearch だけが標準動作する
    Given incsearch は <incsearch> で同じ入力を行う標準 Neovim を比較対象とする
    And 検索欄は Input であり Enter では未確定である
    When 検索欄に「toukyou」を入力する
    Then 検索欄は Original の「toukyou」のままである
    And 入力中の検索結果は比較対象の標準 Neovim と同じである

    Examples:
      | incsearch |
      | 有効      |
      | 無効      |

  @REQ-005
  Scenario: Enter 確定で初めて検索欄を Converted に置き換える
    Given 検索欄は Input であり Original は「toukyou」である
    When Enter で Migemo 確定する
    Then 標準検索へ渡す式は「東京」に一致する Converted である

  @REQ-007
  Scenario Outline: 移植元の本文判定を満たす検索語だけを変換する
    Given 検索欄は Input であり Original は「<word>」である
    When Enter で Migemo 確定する
    Then 標準検索へ渡す式は <expression> である

    Examples:
      | word    | expression |
      | toukyou | Converted  |
      | Toukyou | Converted  |
      | n       | Converted  |
      | -       | Converted  |
      | abc     | Original   |
      | 東京    | Original   |

  @REQ-008 @REQ-009
  Scenario Outline: マジック指定と大小文字指定を各1個まで任意の順序で受け入れる
    Given 検索欄は Input であり Original は「<input>」である
    When Enter で Migemo 確定する
    Then 標準検索へ渡す式は Converted である
    And Converted に明示指定「<case>」が保持される

    Examples:
      | input       | case |
      | \ctoukyou   | \c   |
      | \Ctoukyou   | \C   |
      | \v\ctoukyou | \c   |
      | \c\vtoukyou | \c   |
      | \m\Ctoukyou | \C   |
      | \C\mtoukyou | \C   |
      | \M\ctoukyou | \c   |
      | \c\Mtoukyou | \c   |
      | \V\Ctoukyou | \C   |
      | \C\Vtoukyou | \C   |

  @REQ-009
  Scenario Outline: 明示的な大小文字指定をオプションより優先する
    Given ignorecase は <ignorecase> で smartcase は <smartcase> である
    And 検索欄の Original は「<input>」である
    When Enter で Migemo 確定する
    Then Converted は明示指定「<case>」を保持する
    And Converted の大小文字の扱いは <comparison> である

    Examples:
      | ignorecase | smartcase | input     | case | comparison |
      | 無効       | 有効      | \ctoukyou | \c   | 区別しない |
      | 有効       | 無効      | \Ctoukyou | \C   | 区別する   |

  @REQ-010
  Scenario Outline: 明示指定がなければ変換前の検索語で大小文字の扱いを決める
    Given ignorecase は <ignorecase> で smartcase は <smartcase> である
    And 検索欄の Original は「<word>」で大小文字指定がない
    When Enter で Migemo 確定する
    Then Converted の大小文字の扱いは <comparison> である
    And 生成式に新たに含まれる文字は smartcase の判定を変えない

    Examples:
      | ignorecase | smartcase | word    | comparison |
      | 無効       | 無効      | toukyou | 区別する   |
      | 無効       | 有効      | Toukyou | 区別する   |
      | 有効       | 無効      | toukyou | 区別しない |
      | 有効       | 無効      | Toukyou | 区別しない |
      | 有効       | 有効      | toukyou | 区別しない |
      | 有効       | 有効      | Toukyou | 区別する   |

  @REQ-007 @REQ-008 @REQ-011 @REQ-012
  Scenario Outline: 対象外入力は無通知で Original の標準検索に渡す
    Given 検索欄の Original は「<input>」である
    And 同じ入力を標準検索する Neovim を比較対象とする
    When Enter で Migemo 確定する
    Then 標準検索へ渡す検索欄は Original と同じである
    And 検索結果は比較対象と同じである
    And プラグインは変換対象外であることを通知しない

    Examples:
      | input         |
      | abc           |
      | 東京          |
      | toukyou.*     |
      | toukyou/e     |
      | \v\mtoukyou   |
      | \c\Ctoukyou   |
      | \v\vtoukyou   |
      | toukyou\c     |
      | toukyou\v     |
      | \iquery       |

  @REQ-017
  Scenario: 未割り当ての C-j は Eligible な語も Original のまま確定する
    Given コマンドラインの <C-j> は未割り当てである
    And 検索欄の Original は「toukyou」である
    And バッファには「toukyou」と「東京」がある
    When <C-j> で Plain 確定する
    Then 検索は「東京」への Migemo 変換ではなく Original の標準検索となる

  @REQ-018 @REQ-019
  Scenario: 成功した Converted が標準の履歴と検索レジスタに残る
    Given 検索欄の Original は「toukyou」である
    When Enter で Migemo 確定する
    Then 標準の検索履歴の最新の式は Converted と等しい
    And 検索レジスタ @/ は同じ Converted と等しい

  @REQ-020
  Scenario Outline: n と N は Converted を持つ標準検索の動作に従う
    Given Migemo 確定済みの Converted と検索方向を持つ
    And 同じバッファ・カーソル・検索式・検索方向の標準 Neovim を比較対象とする
    When <operation> で検索を繰り返す
    Then カーソル位置と検索状態は比較対象と同じである

    Examples:
      | operation |
      | n         |
      | N         |

  @REQ-021
  Scenario Outline: 空の検索は標準検索の動作に従う
    Given Converted が検索レジスタに残っている
    And 同じ検索状態の標準 Neovim を比較対象とする
    When <direction> の空の検索欄を Enter で確定する
    Then カーソル位置と検索状態は比較対象と同じである

    Examples:
      | direction |
      | /         |
      | ?         |

  @REQ-022
  Scenario Outline: 単語検索は標準検索の動作に従う
    Given 同じバッファ・カーソル・検索状態の標準 Neovim を比較対象とする
    When <operation> の単語検索を行う
    Then カーソル位置と検索状態は比較対象と同じである

    Examples:
      | operation |
      | *         |
      | #         |

  @REQ-023 @REQ-024
  Scenario Outline: 検出障害を通知して Original の標準検索を確定する
    Given 検索欄の Original は「toukyou」である
    And <failure> を呼び出し側が検出できる
    And 同じ Original を標準検索する Neovim を比較対象とする
    When Enter で Migemo 確定する
    Then プラグインは検出障害を利用者へ通知する
    And 標準検索へ渡す検索欄は Original のままである
    And 検索結果は比較対象と同じである

    Examples:
      | failure                |
      | Go プロセスの起動失敗  |
      | ローカル辞書の読込失敗 |
      | 同期 RPC が返すエラー  |

  @REQ-029 @REQ-030
  Scenario Outline: 遅延起動を含む検索確定はビルドとダウンロードを行わない
    Given セットアップで作ったバイナリとローカルのコンパクト辞書がある
    And Go プロセスは <process> である
    And ビルドとダウンロードの実行を禁止し違反を観測できる
    And 検索欄の Original は「toukyou」で前方に「東京」がある
    When Enter で Migemo 確定する
    Then ビルドとダウンロードを一度も実行せず「東京」に移動する

    Examples:
      | process |
      | Stopped |
      | Started |
