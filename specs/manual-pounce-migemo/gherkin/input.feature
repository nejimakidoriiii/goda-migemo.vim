Feature: 入力更新とジャンプの確定

  @REQ-023
  Scenario Outline: 既存検索と同じ判定で検索方式を選ぶ
    Given 既存検索の変換対象判定は <input> を <eligibility> とする
    And 対象入力の Migemo 変換は成功する
    When ジャンプの Input を <input> に更新する
    Then <method> の候補を表示する

    Examples:
      | input             | eligibility | method |
      | toukyou           | 対象        | Migemo |
      | \v\ctoukyou       | 対象        | Migemo |
      | \C\Vtoukyou       | 対象        | Migemo |
      | n                 | 対象        | Migemo |
      | -                 | 対象        | Migemo |
      | 空                | 対象外      | Fuzzy  |
      | abc               | 対象外      | Fuzzy  |
      | 東京              | 対象外      | Fuzzy  |
      | toukyou.*         | 対象外      | Fuzzy  |
      | toukyou\c         | 対象外      | Fuzzy  |
      | \v\mtoukyou       | 対象外      | Fuzzy  |
      | \c\Ctoukyou       | 対象外      | Fuzzy  |

  @REQ-023
  Scenario Outline: 入力源によらず同じ方式判定を行う
    Given <source> の Input が toukyou である
    And Migemo 変換は成功する
    When その入力でジャンプの候補を更新する
    Then Migemo の日本語の候補を表示する

    Examples:
      | source         |
      | 初期文字列     |
      | レジスタ       |
      | 式展開         |
      | 繰り返し       |
      | 文字追加後     |
      | Backspace 後   |
      | C-h 後         |

  @REQ-023 @REQ-043
  Scenario: 編集によって Migemo から Fuzzy に切り替わる
    Given Input toukyou の Migemo 候補が表示されている
    And ドットは選択・編集・取消キーに割り当てられていない
    When 利用者がドットを入力する
    Then Input は toukyou. である
    And toukyou. の Fuzzy 候補を表示する

  @REQ-023 @REQ-013
  Scenario: 削除によって Fuzzy から Migemo に戻る
    Given Input toukyou. の Fuzzy 候補が表示されている
    And Migemo 変換は成功する
    When 利用者が Backspace を入力する
    Then Input は toukyou である
    And Migemo の候補を表示する

  @REQ-024
  Scenario: Migemo 変換失敗をエラー通知する
    Given Input toukyou は変換対象である
    And その入力の Migemo 変換が失敗する
    When ジャンプがその入力で候補を更新する
    Then 既存検索に合わせたエラー通知を行う

  @REQ-025
  Scenario: 変換失敗後は変換前の入力でファジー検索を続ける
    Given Input toukyou の Migemo 変換が失敗する
    And 可視行に文字列 toukyou がある
    When ジャンプがその入力で候補を更新する
    Then Input は toukyou のままである
    And toukyou の Fuzzy 候補を表示する
    And Editing を継続する

  @REQ-026 @REQ-043
  Scenario: 候補がなくても入力文字を追加できる
    Given Editing の Input は東で Candidate は0件である
    And 京は選択・編集・取消キーに割り当てられていない
    When 利用者が京を入力する
    Then Input は東京である
    And Editing を継続する

  @REQ-013
  Scenario Outline: 末尾の日本語を一文字単位で削除する
    Given Editing の Input は <before> である
    When 利用者が <key> を入力する
    Then Input は <after> である
    And Input は有効な UTF-8 のままである

    Examples:
      | before | key       | after |
      | 東京   | Backspace | 東    |
      | 東京   | C-h       | 東    |
      | 東     | Backspace | 空    |
      | 空     | C-h       | 空    |

  @REQ-014 @REQ-023
  Scenario: 全消去後も方式判定を更新する
    Given Editing の Input は toukyou である
    When 利用者が C-u を入力する
    Then Input は空である
    And 空入力の Fuzzy として Editing を継続する

  @REQ-010
  Scenario: 表示中のラベルでその候補を選択する
    Given Candidate A に Label F が表示されている
    And A は現在ウィンドウとは別の対象ウィンドウにある
    When 利用者が F を入力する
    Then A のウィンドウと位置へ移動する
    And Selected としてジャンプを終える

  @REQ-011
  Scenario: 最良候補キーは最上位を選択する
    Given 順位1の Candidate A と順位2の Candidate B がある
    When 利用者が最良候補の選択キーを入力する
    Then A のウィンドウと位置へ移動する
    And Selected としてジャンプを終える

  @REQ-012
  Scenario: 取消は開始時のウィンドウと位置を維持する
    Given Origin はウィンドウ A の行10列6である
    And 入力編集後も Editing であり別ウィンドウにも Candidate がある
    When 利用者が Escape を入力する
    Then ウィンドウ A の行10列6にとどまる
    And Cancelled としてジャンプを終える

  @REQ-050
  Scenario Outline: 選択または取消後にジャンプの表示を残さない
    Given <method> のジャンプが Editing である
    And 対象ウィンドウ A と B にそのジャンプの候補ラベルと強調表示がある
    And そのジャンプの入力プロンプトが表示されている
    When 利用者が <operation>
    Then <phase> としてジャンプを終える
    And A と B にそのジャンプの候補ラベルと強調表示は残らない
    And そのジャンプの入力プロンプトは残らない

    Examples:
      | method | operation                  | phase     |
      | Fuzzy  | 表示中の Label を選択する   | Selected  |
      | Fuzzy  | 最良候補の選択キーを押す    | Selected  |
      | Fuzzy  | Escape を入力する           | Cancelled |
      | Migemo | 表示中の Label を選択する   | Selected  |
      | Migemo | 最良候補の選択キーを押す    | Selected  |
      | Migemo | Escape を入力する           | Cancelled |

  @REQ-027
  Scenario Outline: 候補選択以外の入力更新では移動しない
    Given Origin はウィンドウ A の行10列6であり Editing である
    And <condition>
    When <operation>
    Then 現在ウィンドウとカーソル位置は A の行10列6のままである

    Examples:
      | condition                         | operation                     |
      | 別ウィンドウに Candidate がある    | 利用者が未割当の文字を追加する |
      | 日本語 Input がある               | 利用者が Backspace を入力する  |
      | 非空の Input がある               | 利用者が C-u を入力する        |
      | Migemo 変換が失敗する              | ジャンプが候補を更新する       |
      | Candidate が0件である              | 利用者が未割当の文字を追加する |

  @REQ-040 @REQ-041
  Scenario Outline: ジャンプは検索履歴と検索レジスタを変更しない
    Given 検索履歴と @/ が既存の値を持つ
    And Editing であり <condition>
    When <operation>
    Then 検索履歴は既存の値のままである
    And @/ は既存の値のままである

    Examples:
      | condition                      | operation                      |
      | 選択できる Candidate がある     | 利用者がその Label を選択する   |
      | 選択できる Candidate がある     | 利用者が Escape を入力する      |
      | Migemo 変換が失敗する           | ジャンプが候補を更新する        |
      | レジスタ / の初期入力を使う     | 利用者が未割当の文字を追加する  |

  @REQ-043
  Scenario: 未割当の入力文字を末尾に追加する
    Given Editing の Input は東である
    And 京は選択・編集・取消キーに割り当てられていない
    And 京は無視対象の制御文字ではない
    When 利用者が京を入力する
    Then Input は東京である

  @REQ-043 @REQ-044
  Scenario: 未割当の制御文字は入力を変更しない
    Given Editing の Input は toukyou である
    And C-b は候補選択キーに割り当てられていない
    When 利用者が C-b を入力する
    Then Input は toukyou のままである
    And C-b は Input の末尾へ追加されない
    And 現在ウィンドウとカーソル位置は変わらない
