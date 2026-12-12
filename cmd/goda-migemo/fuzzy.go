package main

import (
	"context"
	"math"
	"sort"
	"unicode"
	"unicode/utf8"

	"github.com/Shougo/goda.vim/sdk"
)

const (
	maxFuzzyLength    = 1024
	maxMatchesPerLine = 10
	consecutiveBonus  = 1.0
	wordBonus         = 0.8
)

type fuzzyPosition struct {
	Win int `json:"win"`
	Row int `json:"row"`
	Col int `json:"col"`
}

type fuzzyLine struct {
	Win  int    `json:"win"`
	Row  int    `json:"row"`
	Text string `json:"text"`
}

type fuzzyHit struct {
	Win     int     `json:"win"`
	Row     int     `json:"row"`
	Col     int     `json:"col"`
	Columns []int   `json:"columns"`
	Score   float64 `json:"score"`
}

func fuzzyRequest(_ context.Context, _ sdk.Host, args []any) (any, error) {
	var input string
	var origin fuzzyPosition
	var lines []fuzzyLine
	if err := sdk.DecodeArgs(args, &input, &origin, &lines); err != nil {
		return nil, err
	}
	return rankFuzzy(input, origin, lines), nil
}

func foldFuzzy(r rune) rune {
	if r >= 'A' && r <= 'Z' {
		return r + ('a' - 'A')
	}
	return r
}

func fuzzyContinuation(score float64, width int) float64 {
	for range width - 1 {
		score = score + consecutiveBonus + wordBonus
	}
	return score
}

func fuzzyMatch(needle, text []rune) ([]int, float64) {
	n, m := len(needle), len(text)
	minScore := math.Inf(-1)
	if n == 0 || n > m {
		return nil, minScore
	}
	matched := 0
	for _, r := range text {
		if foldFuzzy(r) == foldFuzzy(needle[matched]) {
			matched++
			if matched == n {
				break
			}
		}
	}
	if matched != n {
		return nil, minScore
	}

	bonus, gap := make([]float64, m), make([]float64, m)
	widths := make([]int, m)
	prev := '/'
	for j, r := range text {
		widths[j] = utf8.RuneLen(r)
		if prev >= utf8.RuneSelf || (!unicode.IsLetter(prev) && !unicode.IsNumber(prev)) ||
			(prev >= 'a' && prev <= 'z' && r >= 'A' && r <= 'Z') || (j == m-1 && widths[j] == 1) {
			bonus[j] = wordBonus
		}
		gap[j] = -0.1
		if r < utf8.RuneSelf && unicode.IsSpace(r) {
			gap[j] = -0.5
		}
		prev = r
	}

	direct, best := make([]float64, n*m), make([]float64, n*m)
	requirePrevious := make([]bool, n*m)
	for i, r := range needle {
		previous := minScore
		previousStart := minScore
		startHasGap := i < n-1 || utf8.RuneLen(r) > 1
		for j, c := range text {
			idx := i*m + j
			score := minScore
			if i < n-1 {
				previous += gap[j]
			}
			if startHasGap {
				previousStart += gap[j]
			}
			if foldFuzzy(r) == foldFuzzy(c) {
				if i == 0 {
					score = bonus[j]
				} else if j > 0 {
					prior := idx - m - 1
					score = best[prior] + bonus[j]
					previousWithBonus := direct[prior] + consecutiveBonus
					adjacent := previousWithBonus + bonus[j]
					if adjacent > score {
						score = adjacent
					}
					requirePrevious[idx] = math.Max(previousStart, score) == previousWithBonus
				}
				previousStart = math.Max(previousStart, score)
				score = fuzzyContinuation(score, widths[j])
			}
			for range widths[j] - 1 {
				if i < n-1 {
					previous += gap[j]
				}
				if startHasGap {
					previousStart += gap[j]
				}
			}
			previous = math.Max(previous, score)
			direct[idx], best[idx] = score, previous
		}
	}

	positions := make([]int, n)
	required := false
	for i, j := n-1, m-1; i >= 0; i-- {
		for ; j >= 0; j-- {
			idx := i*m + j
			if direct[idx] != minScore && (required || direct[idx] == best[idx]) {
				required = requirePrevious[idx]
				positions[i] = j
				j--
				break
			}
		}
	}
	return positions, best[len(best)-1]
}

func fuzzyProximity(origin, hit fuzzyPosition) float64 {
	if origin.Win != hit.Win {
		return 0
	}
	if origin == hit {
		return -1e6
	}
	row, col := float64(hit.Row)-float64(origin.Row), float64(hit.Col)-float64(origin.Col)
	score := 0.5
	if row == 0 {
		score++
	}
	score -= math.Abs(row) * 1e-3
	if row < 0 {
		score -= 0.5e-3
	}
	score -= math.Abs(col) * 1e-6
	if col < 0 {
		score -= 0.5e-6
	}
	return score
}

func rankFuzzy(input string, origin fuzzyPosition, lines []fuzzyLine) []fuzzyHit {
	needle := []rune(input)
	hits := make([]fuzzyHit, 0)
	if len(needle) == 0 || len(needle) > maxFuzzyLength {
		return hits
	}
	best := -1000.0
	for _, line := range lines {
		if len(line.Text) > maxFuzzyLength {
			continue
		}
		text := []rune(line.Text)
		byteCols := make([]int, 0, len(text))
		for col := range line.Text {
			byteCols = append(byteCols, col)
		}
		count := 0
		var collect func(int, int)
		collect = func(start, end int) {
			if count == maxMatchesPerLine {
				return
			}
			positions, score := fuzzyMatch(needle, text[start:end])
			if len(positions) == 0 {
				return
			}
			first, last := start+positions[0], start+positions[len(positions)-1]
			for i, pos := range positions {
				positions[i] = byteCols[start+pos]
			}
			position := fuzzyPosition{Win: line.Win, Row: line.Row, Col: positions[0]}
			score += fuzzyProximity(origin, position)
			score += float64(len(hits)) * 1e-9
			hits = append(hits, fuzzyHit{Win: position.Win, Row: position.Row, Col: position.Col,
				Columns: positions, Score: score})
			best = math.Max(best, score)
			count++
			collect(start, first)
			collect(last+1, end)
		}
		collect(0, len(text))
	}
	hits = filterFuzzy(hits, best)
	sort.SliceStable(hits, func(i, j int) bool { return hits[i].Score > hits[j].Score })
	return hits
}

func filterFuzzy(hits []fuzzyHit, best float64) []fuzzyHit {
	kept := hits[:0]
	for _, hit := range hits {
		if hit.Score > best/2 {
			kept = append(kept, hit)
		}
	}
	return kept
}
