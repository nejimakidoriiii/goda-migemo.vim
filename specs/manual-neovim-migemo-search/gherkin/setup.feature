Feature: Migemo 検索のセットアップと利用者による操作選択

  @REQ-025
  Scenario: 配布する変換器は指定のライブラリと辞書を使う
    Given 実装の依存関係と辞書の出所を検査できる
    When 配布構成を確認する
    Then 変換器は gomigemo を用いる
    And 辞書の出所は yet-another-migemo-dict である

  @REQ-026
  Scenario: セットアップで Go バイナリを用意する
    Given Go と goda.vim を使うプラグインのソースがある
    When セットアップを実行する
    Then プラグインの実行バイナリがビルドされている

  @REQ-027
  Scenario: セットアップでローカルのコンパクト辞書を用意する
    Given 入力となる Migemo 辞書がある
    When セットアップを実行する
    Then Go プロセスが読めるコンパクト形式の辞書がローカルにある

  @REQ-028
  Scenario: プロセス起動時にローカルのコンパクト辞書を読み込む
    Given Go バイナリと固定辞書のコンパクト形式がローカルにある
    And Go プロセスは Stopped である
    When そのローカル辞書パスを指定して Go プロセスを起動する
    Then 起動した変換器は固定辞書の「toukyou」を「東京」に一致する式に変換できる

  @REQ-013
  Scenario: 未割り当ての CR では Migemo 確定を自動で使える
    Given コマンドラインの <CR> は未割り当てである
    And セットアップ済みのプラグインが有効になっている
    And 検索欄の Original は「toukyou」で前方に「東京」がある
    When Enter で確定する
    Then Converted で前方の「東京」を検索する

  @REQ-014
  Scenario: 既存の CR マッピングを上書きしない
    Given コマンドラインの <CR> には内容と結果を判別できる既存マッピングがある
    When プラグインを有効にする
    Then 既存マッピングの定義と実行結果は有効化前と同じである

  @REQ-015
  Scenario: 利用者が既存マッピングへ Plug の変換操作を組み込める
    Given 既存の <CR> マッピングはプラグインに上書きされていない
    And 利用者は提供された <Plug> の Migemo 変換操作を既存マッピングへ組み込んでいる
    And 検索欄の Original は「toukyou」で前方に「東京」がある
    When そのマッピングで Enter を確定する
    Then Converted で前方の「東京」を検索する

  @REQ-016
  Scenario: 未割り当ての C-j による通常確定の条件を案内する
    Given プラグインの利用者向け案内を閲覧できる
    When 通常確定の操作案内を読む
    Then コマンドラインの <C-j> が未割り当ての場合に通常確定できると説明されている
