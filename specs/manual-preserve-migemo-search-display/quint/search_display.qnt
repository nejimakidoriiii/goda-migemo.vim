// 単一セッションの検査用抽象化。実装方法と表示 API は指定しない。
// Converted の記号値は正規表現ではない。検索結果とプレビューは Gherkin で扱う。
module search_display {
  type Phase = Input | Confirmed
  type State = {
    phase: Phase,
    direction: str,
    original: str,
    displayDirection: str,
    displayText: str,
    history: str,
    searchRegister: str,
  }

  var s: State

  pure val directions = Set("/", "?")
  pure val originals = Set("toukyou", "kyouto")

  pure def initialState(direction: str): State = {
    phase: Input,
    direction: direction,
    original: "toukyou",
    displayDirection: direction,
    displayText: "toukyou",
    history: "",
    searchRegister: "",
  }

  pure def canEdit(state: State): bool = state.phase == Input
  pure def applyEdit(state: State, original: str): State =
    { ...state, original: original, displayText: original }

  pure def expression(original: str): str =
    if (original == "toukyou") "Converted(toukyou)" else "Converted(kyouto)"

  pure def canConfirm(state: State): bool = state.phase == Input
  pure def applyConfirm(state: State): State = {
    ...state,
    phase: Confirmed,
    displayDirection: state.direction,
    displayText: state.original,
    history: expression(state.original),
    searchRegister: expression(state.original),
  }

  pure def canOpenInput(state: State): bool = state.phase == Confirmed
  pure def applyOpenInput(state: State, direction: str, original: str): State = {
    ...state,
    phase: Input,
    direction: direction,
    original: original,
    displayDirection: direction,
    displayText: original,
  }

  action init = {
    nondet direction = directions.oneOf()
    s' = initialState(direction)
  }

  // REQ-009: 入力中の編集でも変換前の Original を表示する。
  action editInput = {
    nondet original = originals.oneOf()
    all {
      canEdit(s),
      s' = applyEdit(s, original),
    }
  }

  // REQ-001 REQ-004 REQ-005: 表示は Original、保存する検索式は Converted。
  action confirm = all {
    canConfirm(s),
    s' = applyConfirm(s),
  }

  // REQ-001 REQ-009: 次の検索では新しい方向と Original を表示する。
  action openInput = {
    nondet direction = directions.oneOf()
    nondet original = originals.oneOf()
    all {
      canOpenInput(s),
      s' = applyOpenInput(s, direction, original),
    }
  }

  action step = any { editInput, confirm, openInput }

  // REQ-001: 確定直後の表示は入力と方向を保持する。
  val confirmedDisplay = s.phase == Confirmed implies
    (s.displayDirection == s.direction and s.displayText == s.original)

  // REQ-004: 履歴は表示用の Original ではなく Converted。
  val convertedHistory = s.phase == Confirmed implies
    s.history == expression(s.original)

  // REQ-005: 検索レジスタは表示用の Original ではなく Converted。
  val convertedRegister = s.phase == Confirmed implies
    s.searchRegister == expression(s.original)

  // REQ-009: Input の表示はその時点の入力と方向に一致する。
  val inputDisplay = s.phase == Input implies
    (s.displayDirection == s.direction and s.displayText == s.original)

  val safety = confirmedDisplay and convertedHistory and convertedRegister and inputDisplay

  val editedInputSeen = s.phase == Input and s.original == "kyouto"
  val forwardConfirmedSeen = s.phase == Confirmed and s.direction == "/"
  val backwardConfirmedSeen = s.phase == Confirmed and s.direction == "?"
}

// 実際の step の直前状態を記録する独立した遷移仕様。
// init/step を制限せず、生成側の guard・expression・invariant を期待値に使わない。
module search_display_transitions {
  import search_display.*

  var before: State
  var observed: bool

  action observeInit = all {
    init,
    before' = {
      phase: Input,
      direction: "/",
      original: "toukyou",
      displayDirection: "/",
      displayText: "toukyou",
      history: "",
      searchRegister: "",
    },
    observed' = false,
  }

  action observeStep = all {
    step,
    before' = s,
    observed' = true,
  }

  // REQ-001: 確定後の表示は同じ遷移の直前に入力された語と方向。
  val displayTransition =
    (observed and before.phase == Input and s.phase == Confirmed) implies
      (s.displayDirection == before.direction and s.displayText == before.original)

  // REQ-004: 表示だけでなく履歴まで Original に戻す遷移を禁止する。
  val historyTransition =
    (observed and before.phase == Input and s.phase == Confirmed) implies
      (s.history == (if (before.original == "toukyou")
        "Converted(toukyou)" else "Converted(kyouto)"))

  // REQ-005: 表示だけでなく検索レジスタまで Original に戻す遷移を禁止する。
  val registerTransition =
    (observed and before.phase == Input and s.phase == Confirmed) implies
      (s.searchRegister == (if (before.original == "toukyou")
        "Converted(toukyou)" else "Converted(kyouto)"))

  // REQ-009: 初期入力、編集、新しい入力開始のすべてで変換前の入力を表示する。
  val inputObserved = s.phase == Input implies
    (s.displayDirection == s.direction and s.displayText == s.original)

  val transitionSafety =
    displayTransition and historyTransition and registerTransition and inputObserved

  val editSeen = observed and before.phase == Input and s.phase == Input and
    s.original != before.original
  val openInputSeen = observed and before.phase == Confirmed and s.phase == Input
  val changedDirectionSeen = openInputSeen and s.direction != before.direction
  val changedOriginalSeen = openInputSeen and s.original != before.original
  val differentWordConfirmedSeen = observed and before.phase == Input and
    s.phase == Confirmed and before.history != "" and
    before.history != (if (before.original == "toukyou")
      "Converted(toukyou)" else "Converted(kyouto)")
}
