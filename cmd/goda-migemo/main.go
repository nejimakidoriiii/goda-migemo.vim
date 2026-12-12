package main

import (
	"context"
	"fmt"
	"os"
	"strings"

	"github.com/Shougo/goda.vim/host"
	"github.com/Shougo/goda.vim/sdk"
	"github.com/oguna/gomigemo/migemo"
)

type converter struct {
	dict *migemo.CompactDictionary
	err  error
}

func (converter) Name() string { return "goda_migemo" }

func (c converter) Handlers() map[string]sdk.Handler {
	return map[string]sdk.Handler{
		"fuzzy": fuzzyRequest,
		"query": func(_ context.Context, _ sdk.Host, args []any) (any, error) {
			var word string
			if err := sdk.DecodeArgs(args, &word); err != nil {
				return nil, err
			}
			if word == "" {
				return nil, fmt.Errorf("empty Migemo query")
			}
			if c.err != nil {
				return nil, c.err
			}
			return vimPattern(migemo.QueryAWord(word, c.dict, regexOperators)), nil
		},
	}
}

var regexOperators = migemo.NewRegexOperator("|", "(", ")", "[", "]", "")

func vimPattern(pattern string) string {
	var out strings.Builder
	var members []rune
	var escaped, inClass bool
	for _, r := range pattern {
		switch {
		case !escaped && r == '\\':
			escaped = true
			continue
		case !escaped && !inClass && r == '(':
			out.WriteString(`\%(`)
		case !escaped && !inClass && (r == ')' || r == '|'):
			out.WriteByte('\\')
			out.WriteRune(r)
		case !escaped && r == '[' && !inClass:
			inClass = true
		case !escaped && r == ']' && inClass:
			inClass = false
			writeClass(&out, members)
			members = members[:0]
		case inClass:
			members = append(members, r)
		default:
			writeLiteral(&out, r)
		}
		escaped = false
	}
	return out.String()
}

func needsNumericLiteral(r rune) bool {
	return r < 128 && !(r >= 'A' && r <= 'Z' || r >= 'a' && r <= 'z' || r >= '0' && r <= '9' || r == '_')
}

func writeLiteral(out *strings.Builder, r rune) {
	if needsNumericLiteral(r) {
		fmt.Fprintf(out, `\%%u%04x`, r)
	} else {
		out.WriteRune(r)
	}
}

func writeClass(out *strings.Builder, members []rune) {
	for _, r := range members {
		if needsNumericLiteral(r) {
			out.WriteString(`\%(`)
			for i, member := range members {
				if i > 0 {
					out.WriteString(`\|`)
				}
				writeLiteral(out, member)
			}
			out.WriteString(`\)`)
			return
		}
	}
	out.WriteByte('[')
	for _, r := range members {
		out.WriteRune(r)
	}
	out.WriteByte(']')
}

func main() {
	if len(os.Args) > 1 && os.Args[1] == "compact" {
		if len(os.Args) != 4 {
			fmt.Fprintln(os.Stderr, "usage: goda-migemo compact INPUT_TSV OUTPUT")
			os.Exit(2)
		}
		if err := compact(os.Args[2], os.Args[3]); err != nil {
			fmt.Fprintln(os.Stderr, "goda-migemo:", err)
			os.Exit(1)
		}
		return
	}
	dict, err := loadDictionary(os.Getenv("GODA_MIGEMO_DICT"))
	host.Main(converter{dict: dict, err: err})
}
