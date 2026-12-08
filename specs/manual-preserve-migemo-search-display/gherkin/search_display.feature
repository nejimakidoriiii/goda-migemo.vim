Feature: Migemo 検索確定時の入力表示の保持
  Display は変換前の Original を示し、検索は Converted を使う。

  @REQ-001
  Scenario Outline: Confirmed の Display に Direction と Original が残る
    Given Direction "<Direction>" の Input に Original "toukyou" がある
    And Migemo 変換と該当方向への検索が可能である
    When 利用者が "<CR>" で検索を確定する
    Then Confirmed のコマンドライン領域の Display は "<Display>" である
    And Display に Converted は表示されない

    Examples:
      | Direction | Display  |
      | /         | /toukyou |
      | ?         | ?toukyou |

  @REQ-001
  Scenario Outline: 次の検索の Display は前回の Original と方向を再利用しない
    Given 前回は Direction "<前回方向>" の Original "kyouto" を Migemo 確定している
    And 今回は Direction "<Direction>" の Input に Original "toukyou" がある
    And Migemo 変換と該当方向への検索が可能である
    When 利用者が "<CR>" で今回の検索を確定する
    Then Confirmed のコマンドライン領域の Display は "<Display>" である

    Examples:
      | 前回方向 | Direction | Display  |
      | /        | ?         | ?toukyou |
      | ?        | /         | /toukyou |

  @REQ-002
  Scenario: 順方向の確定はローマ字がないバッファでも前方の東京へ移動する
    Given バッファは1行目が "東京"、2行目が "開始"、3行目が "東京" である
    And カーソルは2行目にある
    And Direction "/" の Input に Original "toukyou" がある
    When 利用者が "<CR>" で Migemo 検索を確定する
    Then カーソルは3行目の "東京" にある

  @REQ-003
  Scenario: 逆方向の確定はローマ字がないバッファでも後方の東京へ移動する
    Given バッファは1行目が "東京"、2行目が "開始"、3行目が "東京" である
    And カーソルは2行目にある
    And Direction "?" の Input に Original "toukyou" がある
    When 利用者が "<CR>" で Migemo 検索を確定する
    Then カーソルは1行目の "東京" にある

  @REQ-004
  Scenario Outline: Display を Original にしても検索履歴には Converted が残る
    Given Direction "<Direction>" の Input に Original "toukyou" がある
    And 同じ入力と設定による基準動作の検索履歴と Converted が分かっている
    When 利用者が "<CR>" で Migemo 検索を確定する
    Then 検索履歴は基準動作と同じである
    And 直近の検索式は Converted であり Original ではない

    Examples:
      | Direction |
      | /         |
      | ?         |

  @REQ-005
  Scenario Outline: Display を Original にしても検索レジスタには Converted が残る
    Given Direction "<Direction>" の Input に Original "toukyou" がある
    And 同じ入力と設定による基準動作の Converted が分かっている
    When 利用者が "<CR>" で Migemo 検索を確定する
    Then 検索レジスタ "@/" は Converted であり Original ではない

    Examples:
      | Direction |
      | /         |
      | ?         |

  @REQ-006
  Scenario Outline: Migemo 確定後の n は標準検索の繰り返しを維持する
    Given Direction "<Direction>" の Original "toukyou" を Migemo 確定している
    And バッファには現在位置の前後に複数の "東京" があり "toukyou" はない
    And 比較対象は同じ Converted と方向、バッファ、カーソル、オプションを持つ標準検索である
    When 利用者が "n" で繰り返し検索する
    Then カーソル位置と検索方向、検索履歴、検索レジスタは比較対象と同じである
    And 検索エラーの有無は比較対象と同じである

    Examples:
      | Direction |
      | /         |
      | ?         |

  @REQ-007
  Scenario Outline: Migemo 確定後の N は標準検索の逆方向の繰り返しを維持する
    Given Direction "<Direction>" の Original "toukyou" を Migemo 確定している
    And バッファには現在位置の前後に複数の "東京" があり "toukyou" はない
    And 比較対象は同じ Converted と方向、バッファ、カーソル、オプションを持つ標準検索である
    When 利用者が "N" で繰り返し検索する
    Then カーソル位置と検索方向、検索履歴、検索レジスタは比較対象と同じである
    And 検索エラーの有無は比較対象と同じである

    Examples:
      | Direction |
      | /         |
      | ?         |

  @REQ-008
  Scenario Outline: Migemo 確定後の空入力は標準検索の再検索を維持する
    Given Direction "<Direction>" の Original "toukyou" を Migemo 確定している
    And バッファには現在位置の前後に複数の "東京" があり "toukyou" はない
    And 比較対象は同じ Converted と方向、バッファ、カーソル、オプションを持つ標準検索である
    When 利用者が空入力の "<再検索方向>" を "<CR>" で確定する
    Then カーソル位置と検索方向、検索履歴、検索レジスタは比較対象と同じである
    And 検索エラーの有無は比較対象と同じである

    Examples:
      | Direction | 再検索方向 |
      | /         | /          |
      | /         | ?          |
      | ?         | /          |
      | ?         | ?          |

  @REQ-009
  Scenario Outline: Input の編集後も Display は基準動作と同じ Original を示す
    Given Direction "<Direction>" の Input に Original "touXkyou" がある
    When 利用者が Input の Original を "toukyou" に編集する
    Then Input の Display は基準動作と同じ "<Direction>toukyou" である
    And Input の Display に Converted は表示されない

    Examples:
      | Direction |
      | /         |
      | ?         |

  @REQ-010
  Scenario Outline: Input のプレビューは方向と incsearch に応じた基準動作を維持する
    Given バッファは順に "東京"、"toukyou"、"開始"、"toukyou"、"東京" の5行である
    And カーソルは3行目から入力を開始している
    And Direction "<Direction>" の Input に Original "touXkyou" がある
    And incsearch は "<incsearch>" である
    When 利用者が Input の Original を "toukyou" に編集する
    Then Input のプレビュー位置は基準動作と同じ "<位置>" である
    And Input のプレビューは Migemo の日本語候補へ変更されない

    Examples:
      | Direction | incsearch | 位置  |
      | /         | 有効      | 4行目 |
      | ?         | 有効      | 2行目 |
      | /         | 無効      | 3行目 |
      | ?         | 無効      | 3行目 |
