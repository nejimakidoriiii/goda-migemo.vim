module candidates

// 対象抽出・照合・順位付けの後に残った Hit を対象とする。
// Row と Col は位置を区別する記号であり数値距離を表さない。
sig Buffer {}
sig Row {}
sig Col {}
sig Window { buffer: one Buffer }
sig Hit {
  window: one Window,
  row: one Row,
  col: one Col
}
sig Candidate {
  hits: some Hit
}

// REQ-030: すべての Hit を、そのバッファ位置の同値類へまとめる。
fact CandidateEquivalence {
  all h: Hit | one c: Candidate | h in c.hits
  all c: Candidate, a, b: c.hits |
    a.window.buffer = b.window.buffer and a.row = b.row and a.col = b.col
  all a, b: Hit |
    (a.window.buffer = b.window.buffer and a.row = b.row and a.col = b.col)
      implies (some c: Candidate | a + b in c.hits)
}

// REQ-030: 同じ位置が別ウィンドウに現れる非空の存在例。
pred SamePositionOneCandidate {
  some disj a, b: Hit |
    a.window != b.window and a.window.buffer = b.window.buffer and
    a.row = b.row and a.col = b.col and
    one c: Candidate | a + b in c.hits
}

// REQ-030: 入力 Hit があるのに候補が0件となる下限違反。
pred MissingCandidate {
  some Hit
  no Candidate
}

// REQ-030: 同じ位置に複数候補がある上限違反。
pred DuplicateCandidates {
  some disj c, d: Candidate |
    some a: c.hits, b: d.hits |
      a.window.buffer = b.window.buffer and a.row = b.row and a.col = b.col
}

// REQ-030: 異なる列を別候補として残す存在例。
pred DifferentPositionsTwoCandidates {
  some disj a, b: Hit |
    a.window.buffer = b.window.buffer and a.row = b.row and a.col != b.col
  #Candidate = 2
}

// REQ-030: 異なるバッファを同じ候補に混ぜる違反。
pred MixedBuffers {
  some c: Candidate | some a, b: c.hits | a.window.buffer != b.window.buffer
}

run SamePositionOneCandidate for 4 but exactly 2 Hit, exactly 2 Window,
  exactly 1 Buffer, exactly 1 Row, exactly 2 Col expect 1
run MissingCandidate for 4 but exactly 2 Hit, exactly 2 Window,
  exactly 1 Buffer, exactly 1 Row, exactly 2 Col expect 0
run DuplicateCandidates for 4 but exactly 2 Hit, exactly 2 Window,
  exactly 1 Buffer, exactly 1 Row, exactly 2 Col expect 0
run DifferentPositionsTwoCandidates for 4 but exactly 2 Hit, exactly 2 Window,
  exactly 1 Buffer, exactly 1 Row, exactly 2 Col expect 1
run MixedBuffers for 4 but exactly 2 Hit, exactly 2 Window,
  exactly 2 Buffer, exactly 1 Row, exactly 2 Col expect 0
