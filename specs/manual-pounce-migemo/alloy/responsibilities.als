module responsibilities

abstract sig Executor {}
one sig Go, Neovim extends Executor {}

abstract sig Responsibility { executor: set Executor }
one sig FuzzyMatch, FuzzyRank, MigemoConvert,
  VimRegexPositions, EditorOperations extends Responsibility {}

// REQ-035: ファジー照合と順位付けは Go の責務。
fact FuzzyInGo {
  FuzzyMatch.executor = Go
  FuzzyRank.executor = Go
}
// REQ-036: Migemo 変換は Go の責務。
fact MigemoInGo { MigemoConvert.executor = Go }
// REQ-037: Vim 正規表現の位置取得は Neovim の責務。
fact RegexInNeovim { VimRegexPositions.executor = Neovim }
// REQ-038: エディタ操作は Neovim の責務。
fact EditorInNeovim { EditorOperations.executor = Neovim }

// 以下は要求から先に決めた、担当が1件・0件・2件・逆の主体の具体例。
// fact を言い換える assert ではなく、許可例と禁止例の存在を直接探す。
// REQ-035
pred FuzzyCorrect { FuzzyMatch.executor = Go and FuzzyRank.executor = Go }
// REQ-035
pred FuzzyMissing { no FuzzyMatch.executor or no FuzzyRank.executor }
// REQ-035
pred FuzzyBoth { #FuzzyMatch.executor = 2 or #FuzzyRank.executor = 2 }
// REQ-035
pred FuzzyWrong { Neovim in FuzzyMatch.executor + FuzzyRank.executor }
// REQ-036
pred MigemoCorrect { MigemoConvert.executor = Go }
// REQ-036
pred MigemoMissing { no MigemoConvert.executor }
// REQ-036
pred MigemoBoth { #MigemoConvert.executor = 2 }
// REQ-036
pred MigemoWrong { MigemoConvert.executor = Neovim }
// REQ-037
pred RegexCorrect { VimRegexPositions.executor = Neovim }
// REQ-037
pred RegexMissing { no VimRegexPositions.executor }
// REQ-037
pred RegexBoth { #VimRegexPositions.executor = 2 }
// REQ-037
pred RegexWrong { VimRegexPositions.executor = Go }
// REQ-038
pred EditorCorrect { EditorOperations.executor = Neovim }
// REQ-038
pred EditorMissing { no EditorOperations.executor }
// REQ-038
pred EditorBoth { #EditorOperations.executor = 2 }
// REQ-038
pred EditorWrong { EditorOperations.executor = Go }

run FuzzyCorrect for 5 expect 1
run FuzzyMissing for 5 expect 0
run FuzzyBoth for 5 expect 0
run FuzzyWrong for 5 expect 0
run MigemoCorrect for 5 expect 1
run MigemoMissing for 5 expect 0
run MigemoBoth for 5 expect 0
run MigemoWrong for 5 expect 0
run RegexCorrect for 5 expect 1
run RegexMissing for 5 expect 0
run RegexBoth for 5 expect 0
run RegexWrong for 5 expect 0
run EditorCorrect for 5 expect 1
run EditorMissing for 5 expect 0
run EditorBoth for 5 expect 0
run EditorWrong for 5 expect 0
