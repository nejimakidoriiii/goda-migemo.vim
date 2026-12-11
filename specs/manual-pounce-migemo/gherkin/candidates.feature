Feature: ジャンプ候補の一致と順位

  @REQ-006
  Scenario: ファジー照合は入力文字の順序を保つ
    Given Input htm は Fuzzy の対象である
    And 可視行に ht_mask と mth がある
    When ジャンプが候補を求める
    Then ht_mask の h と t と m がこの順序で一致する
    And mth は Candidate にならない

  @REQ-007
  Scenario: ファジー順位は参照動作の得点と除外を反映する
    Given 現在ウィンドウの Origin は行5列0である
    And 可視行は次の内容である
      | 行 | 内容    |
      | 1  | fb      |
      | 2  | foo_bar |
      | 3  | foobar  |
      | 4  | barfoo  |
      | 5  | start   |
    When ジャンプが Input fb の Fuzzy 候補を求める
    Then 順位1は行1列0で順位2は行2列0である
    And 行3は近接補正後の最良得点の半分以下として除外する
    And 行4と行5は一致しない

  @REQ-008
  Scenario: 画面外の一致を候補にしない
    Given 対象ウィンドウの可視行は行10から行20である
    And 行9と行10と行20と行21に一致がある
    When ジャンプが候補を求める
    Then 行10と行20の一致は探索対象である
    And 行9と行21の一致は探索対象ではない

  @REQ-009
  Scenario: 候補と選択できるラベルを表示する
    Given 順位のある非空の Candidate 一覧がある
    And accept_keys には選択に使える文字がある
    When ジャンプが候補を表示する
    Then Candidate の一致箇所を表示する
    And accept_keys で選択できる Candidate に Label を表示する

  @REQ-028
  Scenario: Migemo の一致は行をまたがない
    Given Input toukyou の変換結果が東京に一致する
    And 可視行10の内容は東京である
    And 可視行11の末尾は東で行12の先頭は京である
    When ジャンプが Migemo 候補を求める
    Then 行10の東京は Candidate になる
    And 行11から行12へまたがる東京は Candidate にならない

  @REQ-029 @REQ-034
  Scenario: 日本語の一致先頭の文字境界へ移動する
    Given 可視行の内容が前東京後である
    And Input toukyou の Migemo Candidate は東京である
    When 利用者がその Candidate を選択する
    Then カーソルは東の先頭である UTF-8 のバイト位置の列3へ移動する
    And 列4と列5と京の先頭へは移動しない

  @REQ-030
  Scenario: 同じバッファ位置にラベルを重複させない
    Given 対象ウィンドウ A と B は同じバッファを表示している
    And A と B の可視行に同じ行・列の Hit がある
    When ジャンプが候補を表示する
    Then そのバッファ位置の Candidate は1件である
    And 別々の Candidate として二つの Label を割り当てない

  @REQ-030
  Scenario: 異なるバッファ位置を一候補にまとめない
    Given 対象ウィンドウに同じバッファの異なる列の Hit が二つある
    And どちらも照合と順位による候補抽出を通過している
    When ジャンプが候補を表示する
    Then 二つの位置は別々の Candidate である

  @REQ-031 @REQ-032 @REQ-033
  Scenario: Migemo は起点を最後にして指定された順に並べる
    Given タブ内のウィンドウ順は A と B と C であり現在は A である
    And Origin は A の行10列6である
    And A と B と C はそれぞれ別のバッファを表示している
    And Migemo の Hit が次の位置にある
      | ウィンドウ | 行 | 列 |
      | A          | 10 | 6  |
      | A          | 10 | 0  |
      | A          | 10 | 9  |
      | A          | 9  | 6  |
      | A          | 11 | 6  |
      | A          | 9  | 3  |
      | A          | 11 | 9  |
      | B          | 2  | 3  |
      | B          | 1  | 0  |
      | B          | 2  | 0  |
      | C          | 1  | 0  |
    When ジャンプが Migemo 候補の順位を決める
    Then Candidate の順位は次の通りである
      | 順位 | ウィンドウ | 行 | 列 |
      | 1    | A          | 10 | 9  |
      | 2    | A          | 10 | 0  |
      | 3    | A          | 9  | 6  |
      | 4    | A          | 11 | 6  |
      | 5    | A          | 9  | 3  |
      | 6    | A          | 11 | 9  |
      | 7    | B          | 1  | 0  |
      | 8    | B          | 2  | 0  |
      | 9    | B          | 2  | 3  |
      | 10   | C          | 1  | 0  |
      | 11   | A          | 10 | 6  |
