package main

import (
	"context"
	"errors"
	"math"
	"reflect"
	"strings"
	"testing"
)

func TestFuzzyMatchReference(t *testing.T) {
	for _, tc := range []struct {
		input, text string
		columns     []int
		score       float64
	}{
		{"htm", "ht_mask", []int{0, 1, 3}, 2.5},
		{"htm", "mth", nil, math.Inf(-1)},
		{"FB", "fooBar", []int{0, 3}, 1.4},
		{"fb", "fb", []int{0, 1}, 2.6},
		{"fb", "foo_bar", []int{0, 4}, 1.3},
		{"fb", "foobar", []int{0, 3}, 0.6},
		{"fb", "ffb", []int{0, 2}, 1.8},
		{"東", "JR東日本", []int{2}, 3.6},
		{"東", "JR東", []int{2}, 3.6},
		{"fb", "f日b", []int{0, 2}, 1.3},
		{"fb", "f・b", []int{0, 2}, 1.3},
		{"fb", "f__b", []int{0, 3}, 1.4},
		{"fb", "f_b", []int{0, 2}, 1.5},
		{"f", "前foo", []int{1}, 0.8},
		{"f", "aaafoo", []int{3}, 0},
		{"fb", "前fb後", []int{1, 2}, 1.8},
		{"fb", "aaafb後", []int{3, 4}, 1.0},
	} {
		t.Run(tc.input+"/"+tc.text, func(t *testing.T) {
			columns, score := fuzzyMatch([]rune(tc.input), []rune(tc.text))
			if !reflect.DeepEqual(columns, tc.columns) || (score != tc.score && math.Abs(score-tc.score) > 1e-12) {
				t.Fatalf("got (%v, %g), want (%v, %g)", columns, score, tc.columns, tc.score)
			}
		})
	}
}

func TestFuzzyRestoresJapaneseByteColumns(t *testing.T) {
	for _, tc := range []struct {
		input, text string
		columns     [][]int
	}{
		{"東京", "東/JR東京", [][]int{{0, 9}}},
		{"東京", "西/JR東京", [][]int{{6, 9}}},
		{"東京", "東JR東京", [][]int{{0, 8}}},
		{"東京", "西JR東京", [][]int{{5, 8}}},
		{"f東", "ff東", [][]int{{1, 2}}},
		{"f東", "ff_東", [][]int{{0, 3}}},
		{"f東x", "f東123_ff東x", [][]int{{9, 10, 13}}},
		{"東京", "前東京 京東後", [][]int{{3, 6}}},
	} {
		t.Run(tc.text, func(t *testing.T) {
			hits := rankFuzzy(tc.input, fuzzyPosition{Win: 1, Row: 1}, []fuzzyLine{
				{Win: 1, Row: 1, Text: "開始"},
				{Win: 1, Row: 2, Text: tc.text},
			})
			var columns [][]int
			for _, hit := range hits {
				columns = append(columns, hit.Columns)
			}
			if !reflect.DeepEqual(columns, tc.columns) {
				t.Fatalf("got %v, want %v", columns, tc.columns)
			}
		})
	}
}

func TestFuzzyRanksRestoredJapaneseStart(t *testing.T) {
	lines := []fuzzyLine{{Win: 1, Row: 1, Text: "東JR東京"}, {Win: 1, Row: 2, Text: "東京"}}
	for _, tc := range []struct {
		originCol int
		rows      []int
		columns   [][]int
	}{
		{0, []int{2}, [][]int{{0, 3}}},
		{3, []int{1, 2}, [][]int{{0, 8}, {0, 3}}},
	} {
		hits := rankFuzzy("東京", fuzzyPosition{Win: 1, Row: 1, Col: tc.originCol}, lines)
		var rows []int
		var columns [][]int
		for _, hit := range hits {
			rows = append(rows, hit.Row)
			columns = append(columns, hit.Columns)
		}
		if !reflect.DeepEqual(rows, tc.rows) || !reflect.DeepEqual(columns, tc.columns) {
			t.Errorf("origin col %d: got rows %v and columns %v, want %v and %v", tc.originCol, rows, columns, tc.rows, tc.columns)
		}
	}
}

func TestFuzzySequentialByteGap(t *testing.T) {
	origin := fuzzyPosition{Win: 1, Row: 1}
	for _, tc := range []struct {
		text  string
		score float64
		count int
	}{
		{"f東京01bar", 1.3877787807814457e-16, 1},
		{"f東京012bar", -0.099999999999999867, 0},
	} {
		_, score := fuzzyMatch([]rune("fb"), []rune(tc.text))
		hits := rankFuzzy("fb", origin, []fuzzyLine{{Win: 2, Row: 2, Text: tc.text}})
		if score != tc.score || len(hits) != tc.count ||
			(len(hits) == 1 && !reflect.DeepEqual(hits[0].Columns, []int{0, 9})) {
			t.Errorf("%q: got score %.17g and hits %+v", tc.text, score, hits)
		}
	}
}

func TestFuzzyJapaneseByteScores(t *testing.T) {
	for _, tc := range []struct {
		text    string
		columns []int
		score   float64
	}{
		{"関東から京都", []int{3, 12}, 8.2000000000000011},
		{"東から京都", []int{0, 9}, 8.2000000000000011},
		{"関東京都", []int{3, 6}, 9.8000000000000007},
		{"関京から東都", nil, math.Inf(-1)},
	} {
		_, score := fuzzyMatch([]rune("東京"), []rune(tc.text))
		hits := rankFuzzy("東京", fuzzyPosition{Win: 1, Row: 1}, []fuzzyLine{{Win: 1, Row: 2, Text: tc.text}})
		var columns []int
		if len(hits) == 1 {
			columns = hits[0].Columns
		}
		if score != tc.score || len(hits) > 1 || !reflect.DeepEqual(columns, tc.columns) {
			t.Errorf("%q: got score %.17g and hits %+v", tc.text, score, hits)
		}
	}
}

func TestFuzzyMixedWidthRanking(t *testing.T) {
	hits := rankFuzzy("fb", fuzzyPosition{Win: 1, Row: 1}, []fuzzyLine{
		{Win: 1, Row: 2, Text: "f日b"},
		{Win: 1, Row: 3, Text: "f__b"},
	})
	if len(hits) != 2 || hits[0].Row != 3 || hits[1].Row != 2 ||
		!reflect.DeepEqual(hits[1].Columns, []int{0, 4}) {
		t.Fatalf("unexpected ranked hits: %+v", hits)
	}
}

func TestFuzzyWordBoundaryCutoff(t *testing.T) {
	for _, tc := range []struct {
		input, leader, retained, excluded string
		rows                              [2]int
	}{
		{"f", "foo", "前foo", "aaafoo", [2]int{2, 1}},
		{"fb", "fb", "前fb後", "aaafb後", [2]int{1, 2}},
	} {
		t.Run(tc.input, func(t *testing.T) {
			hits := rankFuzzy(tc.input, fuzzyPosition{Win: 1, Row: 5}, []fuzzyLine{
				{Win: 1, Row: 1, Text: tc.leader},
				{Win: 1, Row: 2, Text: tc.retained},
				{Win: 1, Row: 3, Text: tc.excluded},
			})
			if len(hits) != 2 || hits[0].Row != tc.rows[0] || hits[1].Row != tc.rows[1] {
				t.Fatalf("unexpected ranked hits: %+v", hits)
			}
			for _, hit := range hits {
				if hit.Row == 2 && hit.Col != 3 {
					t.Fatalf("unexpected UTF-8 column: %+v", hit)
				}
			}
		})
	}
}

func TestFuzzyLineByteLimit(t *testing.T) {
	hits := rankFuzzy("fb", fuzzyPosition{}, []fuzzyLine{
		{Win: 1, Row: 1, Text: "fb" + strings.Repeat("あ", 340) + "xx"},
		{Win: 1, Row: 2, Text: "fb" + strings.Repeat("あ", 341)},
	})
	if len(hits) != 1 || hits[0].Row != 1 {
		t.Fatalf("unexpected ranked hits: %+v", hits)
	}
}

func TestFuzzyRPCWithoutDictionary(t *testing.T) {
	handler := (converter{err: errors.New("no dictionary")}).Handlers()["fuzzy"]
	output, err := handler(context.Background(), nil, []any{
		"fb",
		map[string]any{"win": 1, "row": 5, "col": 0},
		[]any{
			map[string]any{"win": 1, "row": 1, "text": "fb"},
			map[string]any{"win": 1, "row": 2, "text": "foo_bar"},
			map[string]any{"win": 1, "row": 3, "text": "foobar"},
			map[string]any{"win": 1, "row": 4, "text": "barfoo"},
		},
	})
	if err != nil {
		t.Fatal(err)
	}
	hits := output.([]fuzzyHit)
	if len(hits) != 2 || hits[0].Row != 1 || hits[1].Row != 2 ||
		!reflect.DeepEqual(hits[0].Columns, []int{0, 1}) || !reflect.DeepEqual(hits[1].Columns, []int{0, 4}) {
		t.Fatalf("unexpected ranked hits: %+v", hits)
	}
	if _, err := handler(context.Background(), nil, []any{"fb"}); err == nil {
		t.Fatal("missing RPC arguments were accepted")
	}
}

func TestFuzzyNonOverlappingUTF8Hits(t *testing.T) {
	hits := rankFuzzy("東京", fuzzyPosition{}, []fuzzyLine{{Win: 1, Row: 1, Text: "前東京 東京後"}})
	if len(hits) != 2 || !reflect.DeepEqual(hits[0].Columns, []int{3, 6}) ||
		!reflect.DeepEqual(hits[1].Columns, []int{10, 13}) {
		t.Fatalf("unexpected UTF-8 hits: %+v", hits)
	}
}

func TestFuzzyProximityAndStableOrder(t *testing.T) {
	origin := fuzzyPosition{Win: 1, Row: 10, Col: 3}
	hits := rankFuzzy("fb", origin, []fuzzyLine{
		{Win: 2, Row: 1, Text: "fb"},
		{Win: 3, Row: 1, Text: "fb"},
		{Win: 1, Row: 9, Text: "fb"},
		{Win: 1, Row: 10, Text: "   fb"},
		{Win: 1, Row: 11, Text: "fb"},
	})
	if len(hits) != 4 || hits[0].Row != 11 || hits[1].Row != 9 || hits[2].Win != 3 || hits[3].Win != 2 {
		t.Fatalf("unexpected proximity order: %+v", hits)
	}
}

func TestFuzzyCutoffExcludesExactlyHalf(t *testing.T) {
	hits := filterFuzzy([]fuzzyHit{{Score: 4}, {Score: 2.001}, {Score: 2}, {Score: 1.999}}, 4)
	if len(hits) != 2 || hits[0].Score != 4 || hits[1].Score != 2.001 {
		t.Fatalf("unexpected cutoff: %+v", hits)
	}
}
