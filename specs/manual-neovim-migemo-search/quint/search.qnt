// 単一の同期検索の検査用抽象化。型案は呼び出し元が承認済み。
// 事前セットアップ済みを前提とする。起動とビルド・ダウンロードは別である。
// 入力文法、正規表現、カーソル、履歴、マッピングは Gherkin で扱う。
module search {
  type State = {
    phase: str,
    process: str,
    inputKind: str,
    confirmation: str,
    expression: str,
    notified: bool,
    setupWork: str,
    result: str,
  }

  var s: State

  pure def initialState(process: str): State = {
    phase: "Idle", process: process, inputKind: "Eligible",
    confirmation: "Migemo", expression: "Original",
    notified: false, setupWork: "None", result: "None",
  }

  pure def canOpenInput(state: State): bool =
    Set("Idle", "Confirmed").contains(state.phase)

  pure def inputState(state: State, kind: str, confirmation: str): State = {
    ...state, phase: "Input", inputKind: kind, confirmation: confirmation,
    expression: "Original", notified: false, setupWork: "None", result: "None",
  }

  pure def canRequest(state: State): bool =
    state.phase == "Input" and state.inputKind == "Eligible" and
    state.confirmation == "Migemo"

  pure def originalConfirmation(state: State, result: str, notice: bool): State = {
    ...state, phase: "Confirmed", expression: "Original",
    notified: notice, result: result,
  }

  action init = {
    nondet process = Set("Stopped", "Started").oneOf()
    s' = initialState(process)
  }

  action openInput(kind: str, confirmation: str): bool = all {
    canOpenInput(s),
    s' = inputState(s, kind, confirmation),
  }

  // REQ-005: Input での編集は変換ではない。
  action typeInput(kind: str): bool = all {
    s.phase == "Input",
    s' = { ...s, inputKind: kind },
  }

  // REQ-011 REQ-012 REQ-017: Excluded または Plain は変換せず確定する。
  action confirmOriginal = all {
    s.phase == "Input",
    s.inputKind == "Excluded" or s.confirmation == "Plain",
    s' = originalConfirmation(s,
      if (s.inputKind == "Excluded") "Excluded" else "Plain", false),
  }

  // REQ-005 REQ-031: Enter 確定時にだけ同期要求へ進む。
  // REQ-029 REQ-030: Stopped からの遅延起動はビルドやダウンロードではない。
  action beginRequest = all {
    canRequest(s),
    s' = { ...s, phase: "Waiting", process: "Started", result: "Pending" },
  }

  // REQ-023 REQ-024: 起動時点で検出した障害も Original で確定する。
  action detectStartFailure = all {
    canRequest(s),
    s.process == "Stopped",
    s' = originalConfirmation(s, "DetectedFailure", true),
  }

  // REQ-005 REQ-031: 同期要求の成功応答後に Converted で確定する。
  action succeed = all {
    s.phase == "Waiting",
    s' = { ...s, phase: "Confirmed", expression: "Converted", result: "Success" },
  }

  // REQ-023 REQ-024: 辞書・RPC の障害を検出した場合だけこの遷移を取る。
  action detectFailure = all {
    s.phase == "Waiting",
    s' = originalConfirmation(s, "DetectedFailure", true),
  }

  // REQ-031: 未応答の要求が残ることを許す。完了期限と公平性は仮定しない。
  action awaitResponse = all {
    s.phase == "Waiting",
    s' = s,
  }

  // REQ-005: Enter 確定前の Input は Original のまま。
  val inputUnconverted = s.phase == "Input" implies s.expression == "Original"

  // REQ-011 REQ-012: Excluded は Converted にも Waiting にもならず無通知。
  val excludedUnconverted =
    s.inputKind == "Excluded" implies
      (s.expression == "Original" and s.phase != "Waiting" and not(s.notified))

  // REQ-017: Plain は同期変換要求を起こさない。
  val plainUnconverted =
    s.confirmation == "Plain" implies
      (s.expression == "Original" and s.phase != "Waiting" and not(s.notified))

  // REQ-023 REQ-024: 検出障害の確定は通知済みの Original。
  val detectedFailureFallback =
    s.result == "DetectedFailure" implies
      (s.phase == "Confirmed" and s.expression == "Original" and s.notified)

  // REQ-029: 確定経路では Build を実行しない。
  val noBuild = s.setupWork != "Build"

  // REQ-030: 確定経路では Download を実行しない。
  val noDownload = s.setupWork != "Download"

  // REQ-005 REQ-031: Converted は対象入力の同期成功応答にだけ対応する。
  val convertedOnSuccess =
    s.expression == "Converted" implies
      (s.phase == "Confirmed" and s.result == "Success" and
       s.inputKind == "Eligible" and s.confirmation == "Migemo" and
       s.process == "Started" and not(s.notified))

  // REQ-031: 同期要求の待機状態では Original を保持する。
  val synchronousWaiting =
    s.phase == "Waiting" implies
      (s.expression == "Original" and s.result == "Pending" and
       s.inputKind == "Eligible" and s.confirmation == "Migemo" and
       s.process == "Started")

  // REQ-005 REQ-011 REQ-012 REQ-017 REQ-023 REQ-024 REQ-029 REQ-030 REQ-031
  val safety = inputUnconverted and excludedUnconverted and plainUnconverted and
    detectedFailureFallback and noBuild and noDownload and
    convertedOnSuccess and synchronousWaiting

  val inputSeen = s.phase == "Input"
  val waitingSeen = s.phase == "Waiting"
  val convertedSeen = s.result == "Success"
  val excludedSeen = s.phase == "Confirmed" and s.result == "Excluded"
  val plainSeen = s.phase == "Confirmed" and s.result == "Plain"
  val startFailureSeen = s.result == "DetectedFailure" and s.process == "Stopped"
  val responseFailureSeen = s.result == "DetectedFailure" and s.process == "Started"

  action step = {
    nondet kind = Set("Eligible", "Excluded").oneOf()
    nondet confirmation = Set("Migemo", "Plain").oneOf()
    any {
      openInput(kind, confirmation),
      typeInput(kind),
      confirmOriginal,
      beginRequest,
      detectStartFailure,
      succeed,
      detectFailure,
      awaitResponse,
    }
  }
}

// 成果物内の独立した遷移仕様。search のガードや不変条件を前提にしない。
// before は実際に選ばれた step の直前の状態を記録し、状態遷移を制限しない。
module search_transition_checks {
  import search.*

  var before: State

  action observeInit = all {
    init,
    before' = initialState("Stopped"),
  }

  action observeStep = all {
    step,
    before' = s,
  }

  // REQ-005: Input から Input への編集では式を変更しない。
  val typingPreservesOriginal =
    (before.phase == "Input" and s.phase == "Input") implies
      (s.expression == "Original" and s.process == before.process)

  // REQ-005 REQ-011 REQ-012 REQ-017: 直前の入力が対象外または Plain なら要求しない。
  val excludedOrPlainBefore =
    (before.phase == "Input" and
      (before.inputKind == "Excluded" or before.confirmation == "Plain")) implies
      (s.phase != "Waiting" and s.expression == "Original" and not(s.notified))

  // REQ-005 REQ-031: Waiting へ入る直前に対象入力と Migemo 確定が必要。
  val requestGuardBefore =
    (s.phase == "Waiting" and before.phase != "Waiting") implies
      (before.phase == "Input" and before.inputKind == "Eligible" and
       before.confirmation == "Migemo")

  // REQ-005 REQ-031: 成功に変わった直前の状態は同期応答待ち。
  val successWasWaiting =
    (s.result == "Success" and before.result != "Success") implies
      (before.phase == "Waiting" and s.phase == "Confirmed" and
       s.expression == "Converted")

  // REQ-023 REQ-024: 検出障害への遷移直後は通知済みの Original で確定。
  val detectedFailureTransition =
    (s.result == "DetectedFailure" and before.result != "DetectedFailure") implies
      (s.phase == "Confirmed" and s.expression == "Original" and s.notified)

  // REQ-029 REQ-030: 遷移の前後ともセットアップ作業なし。
  val noSetupTransition =
    before.setupWork == "None" and s.setupWork == "None"

  // REQ-005 REQ-011 REQ-012 REQ-017 REQ-023 REQ-024 REQ-029 REQ-030 REQ-031
  val transitionSafety = typingPreservesOriginal and excludedOrPlainBefore and
    requestGuardBefore and successWasWaiting and detectedFailureTransition and
    noSetupTransition

  val coldRequestSeen =
    before.phase == "Input" and before.process == "Stopped" and s.phase == "Waiting"
  val waitingContinuesSeen = before.phase == "Waiting" and s.phase == "Waiting"
}
