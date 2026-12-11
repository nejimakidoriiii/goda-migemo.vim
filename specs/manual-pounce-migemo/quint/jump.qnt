module jump {
  // Unicode 文字を一要素とする Input。実装のバイト列は抽象化する。
  type Input = List[str]
  type Position = { window: str, buffer: str, row: int, col: int }
  type Session = {
    phase: str,
    input: Input,
    lastInput: Input,
    cursor: Position,
    origin: Position,
    candidates: Set[Position],
    method: str,
    notice: bool,
    history: str,
    register: str,
  }

  pure val Origin: Position = { window: "A", buffer: "X", row: 10, col: 6 }
  pure val First: Position = { window: "A", buffer: "X", row: 10, col: 9 }
  pure val Second: Position = { window: "B", buffer: "Y", row: 1, col: 0 }
  pure val Positions = Set(First, Second, Origin)
  pure val Inputs = Set(
    List(), List("a"), List("a", "n"), List("東"), List("東", "京"), List("a", "."))
  pure val Characters = Set("a", "n", "東", "京", ".")
  pure val Updates = Set("start", "repeat", "append", "backspace", "clear")

  // 既存判定のうち a,n と日本語・ドットを含む部分領域。
  // 任意のローマ字や接頭指定の文法は Gherkin/既存パーサーで確認する。
  pure def eligible(input: Input): bool =
    input.length() > 0 and
      input.indices().forall(i => Set("a", "n").contains(input.nth(i)))

  pure val initial: Session = {
    phase: "Idle", input: List(), lastInput: List(),
    cursor: Origin, origin: Origin, candidates: Set(),
    method: "Fuzzy", notice: false, history: "old-history", register: "old-pattern",
  }

  var s: Session
  // 検査専用の観測値。動作のガードや更新関数から参照しない。
  var before: Session
  var event: str
  var failure: bool

  // REQ-023: 入力源に依存しない方式判定。
  // REQ-024: 対象入力の失敗を通知する。
  // REQ-025: 失敗時も変換前 Input で Fuzzy の Editing を続ける。
  pure def update(old: Session, input: Input, failed: bool, hits: Set[Position]): Session = {
    ...old,
    phase: "Editing",
    input: input,
    lastInput: input,
    candidates: if (input.length() == 0) Set() else hits,
    method: if (eligible(input) and not(failed)) "Migemo" else "Fuzzy",
    notice: eligible(input) and failed,
  }

  pure def pop(input: Input): Input =
    if (input.length() == 0) List() else input.slice(0, input.length() - 1)

  // 順位計算は外部入力の抽象化。ここでは三位置の入力順位を固定する。
  pure def best(hits: Set[Position]): Position =
    if (hits.contains(First)) First else
    if (hits.contains(Second)) Second else Origin

  action init = all {
    s' = initial,
    before' = initial,
    event' = "init",
    failure' = false,
  }

  // REQ-023: 初期入力も共通更新を通す。
  action start(input: Input, failed: bool, hits: Set[Position]): bool = all {
    s.phase != "Editing",
    s' = update({ ...s, origin: s.cursor }, input, failed, hits),
    before' = s,
    event' = "start",
    failure' = failed,
  }

  // REQ-004: 変換後の式ではなく保存された Input で再開。
  // REQ-023: 繰り返しも共通更新を通す。
  action repeat(failed: bool, hits: Set[Position]): bool = all {
    s.phase != "Editing",
    s' = update({ ...s, origin: s.cursor }, s.lastInput, failed, hits),
    before' = s,
    event' = "repeat",
    failure' = failed,
  }

  // REQ-026: 候補の非空をガードにしない。
  // REQ-043: 未割当の Unicode 文字を末尾に追加。
  // REQ-023: 追加後に方式を再評価。
  action appendCharacter(ch: str, failed: bool, hits: Set[Position]): bool = all {
    s.phase == "Editing",
    s' = update(s, s.input.append(ch), failed, hits),
    before' = s,
    event' = "append",
    failure' = failed,
  }

  // REQ-013: Backspace / C-h は同じ一文字削除。
  // REQ-023: 削除後に方式を再評価。
  action backspace(failed: bool, hits: Set[Position]): bool = all {
    s.phase == "Editing",
    s' = update(s, pop(s.input), failed, hits),
    before' = s,
    event' = "backspace",
    failure' = failed,
  }

  // REQ-014: C-u は全消去。
  // REQ-023: 空入力も再評価。
  action clear = all {
    s.phase == "Editing",
    s' = update(s, List(), false, Set()),
    before' = s,
    event' = "clear",
    failure' = false,
  }

  // REQ-010: 直前に提示されていた候補だけを選べる。
  action selectLabel(target: Position): bool = all {
    s.phase == "Editing",
    s.candidates.contains(target),
    s' = { ...s, phase: "Selected", cursor: target, notice: false },
    before' = s,
    event' = "label",
    failure' = false,
  }

  // REQ-011: 空でない候補の最上位を選択。
  action acceptBest = all {
    s.phase == "Editing",
    s.candidates != Set(),
    s' = { ...s, phase: "Selected", cursor: best(s.candidates), notice: false },
    before' = s,
    event' = "best",
    failure' = false,
  }

  // REQ-012: Escape は移動せず終了。
  action cancel = all {
    s.phase == "Editing",
    s' = { ...s, phase: "Cancelled", notice: false },
    before' = s,
    event' = "cancel",
    failure' = false,
  }

  // REQ-044: 未割当制御文字は入力・候補・位置を変更しない。
  action ignoreControl = all {
    s.phase == "Editing",
    s' = s,
    before' = s,
    event' = "ignore",
    failure' = false,
  }

  action step = {
    nondet input = Inputs.oneOf()
    nondet ch = Characters.oneOf()
    nondet failed = Set(false, true).oneOf()
    nondet hits = Positions.powerset().oneOf()
    nondet target = Positions.oneOf()
    any {
      start(input, failed, hits),
      repeat(failed, hits),
      appendCharacter(ch, failed, hits),
      backspace(failed, hits),
      clear,
      selectLabel(target),
      acceptBest,
      cancel,
      ignoreControl,
    }
  }

  // 以下の観測条件は、更新関数や選択ガードを呼び出さず、
  // 実際の step の直前値 before と次状態 s を比較する。
  // REQ-010: 同一遷移内の候補追加と選択でガードを迂回してはならない。
  val labelContract = event == "label" implies all {
    before.phase == "Editing",
    before.candidates.contains(s.cursor),
    s.phase == "Selected",
  }
  // REQ-011: 最上位は入力順位 First,Second,Origin から独立に照合。
  val bestContract = event == "best" implies all {
    before.phase == "Editing",
    before.candidates != Set(),
    s.phase == "Selected",
    s.cursor == (if (before.candidates.contains(First)) First else
      if (before.candidates.contains(Second)) Second else Origin),
  }
  // REQ-004
  val repeatContract = event == "repeat" implies s.input == before.lastInput
  // REQ-012
  val cancelContract = event == "cancel" implies all {
    s.phase == "Cancelled", s.cursor == before.origin, s.cursor == before.cursor,
  }
  // REQ-013: 一文字短い元入力の接頭列であり、途中のバイトを表す要素はない。
  val deletionContract = event == "backspace" implies
    s.input == (if (before.input.length() == 0) List() else
      before.input.slice(0, before.input.length() - 1))
  // REQ-014
  val clearContract = event == "clear" implies s.input == List()
  // REQ-023: 具体化した入力領域では a,n の非空列だけが対象。
  val methodContract = Updates.contains(event) implies
    s.method == (if (s.input.length() > 0 and
      s.input.indices().forall(i => s.input.nth(i) == "a" or s.input.nth(i) == "n") and
      not(failure)) "Migemo" else "Fuzzy")
  // REQ-024 / REQ-025: 失敗は通知し、更新した Input を保存したまま Editing。
  val failureContract = Updates.contains(event) implies all {
    s.notice == (s.input.length() > 0 and
      s.input.indices().forall(i => s.input.nth(i) == "a" or s.input.nth(i) == "n") and
      failure),
    s.phase == "Editing",
    s.lastInput == s.input,
  }
  // REQ-026 / REQ-043: 空候補でも一文字の追加を完了する。
  val appendContract = event == "append" implies all {
    s.phase == "Editing",
    s.input.length() == before.input.length() + 1,
    s.input.slice(0, before.input.length()) == before.input,
  }
  // REQ-027: 選択でない操作は移動しない。
  val noUnselectedMove =
    not(Set("label", "best").contains(event)) implies s.cursor == before.cursor
  // REQ-027 / REQ-012: 入力中と取消後の位置はセッションの Origin。
  val originHeld = Set("Editing", "Cancelled").contains(s.phase) implies s.cursor == s.origin
  // REQ-040: 検索履歴を保存する。
  val historyPreserved = s.history == "old-history" and s.history == before.history
  // REQ-041: 検索レジスタを保存する。
  val registerPreserved = s.register == "old-pattern" and s.register == before.register
  // REQ-013 / REQ-043: 抽象入力に UTF-8 の途中のバイトを含めない。
  val wholeCharacters = s.input.indices().forall(i => Characters.contains(s.input.nth(i)))
  // REQ-044
  val ignoreContract = event == "ignore" implies s == before
  val allInvariants = all {
    labelContract, bestContract, repeatContract, cancelContract,
    deletionContract, clearContract, methodContract, failureContract,
    appendContract, noUnselectedMove, originHeld, historyPreserved,
    registerPreserved, wholeCharacters, ignoreContract,
  }

  val started = event == "start"
  val repeated = event == "repeat"
  val appended = event == "append"
  val deleted = event == "backspace"
  val cleared = event == "clear"
  val labelSelected = event == "label"
  val bestSelected = event == "best"
  val cancelled = event == "cancel"
  val ignored = event == "ignore"
  val emptyEdited = event == "append" and before.candidates == Set()
  val japaneseDeleted = event == "backspace" and before.input == List("東", "京")
  val conversionFailed = Updates.contains(event) and s.notice and s.method == "Fuzzy"
  val migemoUsed = Updates.contains(event) and s.method == "Migemo"
  val switchedToFuzzy = Updates.contains(event) and before.method == "Migemo" and s.method == "Fuzzy"
  val switchedToMigemo = Updates.contains(event) and before.method == "Fuzzy" and s.method == "Migemo"
}
