package main

import (
	"context"
	"errors"
	"io"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestCompactDictionaryAndHandler(t *testing.T) {
	output := filepath.Join(t.TempDir(), "dict")
	if err := compact("../../tests/fixtures/migemo.tsv", output); err != nil {
		t.Fatal(err)
	}
	dict, err := loadDictionary(output)
	if err != nil {
		t.Fatal(err)
	}
	c := converter{dict: dict}
	if c.Name() != "goda_migemo" {
		t.Fatalf("unexpected plugin name: %q", c.Name())
	}
	query := c.Handlers()["query"]
	got, err := query(context.Background(), nil, []any{"toukyou"})
	pattern, ok := got.(string)
	if err != nil || !ok || !strings.Contains(pattern, "東京") {
		t.Fatalf("query = %v, %v", got, err)
	}
	for _, invalid := range []any{42, ""} {
		if got, err := query(context.Background(), nil, []any{invalid}); got != nil || err == nil {
			t.Fatalf("query(%v) = %v, %v", invalid, got, err)
		}
	}
	loadErr := errors.New("dictionary load failed")
	got, err = (converter{err: loadErr}).Handlers()["query"](context.Background(), nil, []any{"toukyou"})
	if got != nil || !errors.Is(err, loadErr) {
		t.Fatalf("query with dictionary failure = %v, %v", got, err)
	}
}

func TestInvalidDictionary(t *testing.T) {
	dir := t.TempDir()
	input := filepath.Join(dir, "input")
	output := filepath.Join(dir, "output")
	if err := os.WriteFile(input, []byte("bad\n"), 0600); err != nil {
		t.Fatal(err)
	}
	if err := compact(input, output); err == nil {
		t.Fatal("accepted malformed TSV")
	}
	if _, err := os.Stat(output); !errors.Is(err, os.ErrNotExist) {
		t.Fatalf("malformed TSV left an output: %v", err)
	}
	for _, path := range []string{"", output, input} {
		if dict, err := loadDictionary(path); dict != nil || err == nil {
			t.Fatalf("loadDictionary(%q) = %v, %v", path, dict, err)
		}
	}
}

func TestCompactSizeRejectsTruncationAndOversizedCounts(t *testing.T) {
	output := filepath.Join(t.TempDir(), "dict")
	if err := compact("../../tests/fixtures/migemo.tsv", output); err != nil {
		t.Fatal(err)
	}
	data, err := os.ReadFile(output)
	if err != nil {
		t.Fatal(err)
	}
	if !validCompactSize(data) || validCompactSize(data[:len(data)-1]) || validCompactSize(append(data, 0)) {
		t.Fatal("dictionary size check did not distinguish a complete dictionary")
	}
	if validCompactSize([]byte{0xff, 0xff, 0xff, 0xff}) {
		t.Fatal("accepted a count larger than the file")
	}
}

type failedDictionaryRead struct{}

func (failedDictionaryRead) Read([]byte) (int, error) { return 0, io.ErrUnexpectedEOF }

func TestCompactFromValidatesBeforePlacement(t *testing.T) {
	path := filepath.Join(t.TempDir(), "dict")
	const entry = "とうきょう\t東京\n"
	if err := compactFrom(strings.NewReader(entry+";注記\n\n"), path); err != nil {
		t.Fatal(err)
	}
	saved, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	dict, err := loadDictionary(path)
	if err != nil {
		t.Fatal(err)
	}
	response, err := (converter{dict: dict}).Handlers()["query"](context.Background(), nil, []any{"toukyou"})
	pattern, ok := response.(string)
	if err != nil || !ok || !strings.Contains(pattern, "東京") {
		t.Fatalf("query = %v, %v", response, err)
	}
	for _, tc := range []struct {
		name string
		make func() io.Reader
		want error
	}{
		{"invalid later line", func() io.Reader { return strings.NewReader(entry + " ;注記\n") }, nil},
		{"failed later read", func() io.Reader {
			return io.MultiReader(strings.NewReader(entry), failedDictionaryRead{})
		}, io.ErrUnexpectedEOF},
	} {
		t.Run(tc.name, func(t *testing.T) {
			for _, output := range []string{path, path + ".new"} {
				err := compactFrom(tc.make(), output)
				if err == nil || tc.want != nil && !errors.Is(err, tc.want) {
					t.Fatalf("compactFrom error = %v", err)
				}
				got, err := os.ReadFile(output)
				if output == path && (err != nil || string(got) != string(saved)) {
					t.Fatalf("existing dictionary changed: %v", err)
				}
				if output != path && !errors.Is(err, os.ErrNotExist) {
					t.Fatalf("failed read created an output: %v", err)
				}
			}
		})
	}
}
