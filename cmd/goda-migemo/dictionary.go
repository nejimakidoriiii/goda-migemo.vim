package main

import (
	"bufio"
	"encoding/binary"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"

	"github.com/oguna/gomigemo/migemo"
)

func loadDictionary(path string) (dict *migemo.CompactDictionary, err error) {
	if path == "" {
		return nil, fmt.Errorf("GODA_MIGEMO_DICT is not set")
	}
	data, err := os.ReadFile(path)
	if err != nil {
		return nil, fmt.Errorf("read compact dictionary: %w", err)
	}
	if !validCompactSize(data) {
		return nil, fmt.Errorf("invalid compact dictionary size: %q", path)
	}
	defer func() {
		if recover() != nil {
			dict, err = nil, fmt.Errorf("invalid compact dictionary: %q", path)
		}
	}()
	dict = migemo.NewCompactDictionary(data)
	if dict == nil {
		return nil, fmt.Errorf("invalid compact dictionary: %q", path)
	}
	return dict, nil
}

func validCompactSize(data []byte) bool {
	const packedBits = 0
	for _, width := range [...]uint64{1, packedBits, 2, packedBits, packedBits, 4} {
		if len(data) < 4 {
			return false
		}
		count := uint64(binary.BigEndian.Uint32(data))
		data = data[4:]
		size := count * width
		if width == packedBits {
			if count > (1<<32)-64 {
				return false
			}
			size = ((count + 63) / 64) * 8
		}
		if size > uint64(len(data)) {
			return false
		}
		data = data[size:]
	}
	return len(data) == 0
}

func compact(input, output string) error {
	f, err := os.Open(input)
	if err != nil {
		return err
	}
	defer f.Close()
	if err := compactFrom(f, output); err != nil {
		return fmt.Errorf("compact dictionary %q: %w", input, err)
	}
	return nil
}

type validatedTSV struct {
	scanner *bufio.Scanner
	pending strings.Reader
	entries int
	err     error
}

func (r *validatedTSV) Read(p []byte) (int, error) {
	if len(p) == 0 {
		return 0, nil
	}
	for r.pending.Len() == 0 && r.err == nil {
		if !r.scanner.Scan() {
			r.err = r.scanner.Err()
			if r.err != nil {
				return 0, r.err
			}
			return 0, io.EOF
		}
		line := r.scanner.Text()
		if line == "" || strings.HasPrefix(line, ";") {
			continue
		}
		key, values, ok := strings.Cut(line, "\t")
		if !ok || key == "" || values == "" {
			r.err = fmt.Errorf("expected a key and candidates separated by tabs")
			break
		}
		r.entries++
		r.pending.Reset(line + "\n")
	}
	if r.err != nil {
		return 0, r.err
	}
	return r.pending.Read(p)
}

func compactFrom(input io.Reader, output string) (err error) {
	reader := &validatedTSV{scanner: bufio.NewScanner(input)}
	defer func() {
		if cause := recover(); cause != nil {
			if reader.err != nil {
				err = reader.err
			} else if reader.entries == 0 {
				err = fmt.Errorf("no dictionary entries")
			} else {
				err = fmt.Errorf("could not compact dictionary: %v", cause)
			}
		}
	}()
	dict := migemo.BuildDictionaryFromMigemoDictFile(reader)
	if reader.err != nil {
		return reader.err
	}
	if reader.entries == 0 {
		return fmt.Errorf("no dictionary entries")
	}
	f, err := os.CreateTemp(filepath.Dir(output), ".goda-migemo-*")
	if err != nil {
		return err
	}
	defer os.Remove(f.Name())
	defer f.Close()
	dict.Save(f)
	if err := f.Sync(); err != nil {
		return err
	}
	if err := f.Close(); err != nil {
		return err
	}
	if _, err := loadDictionary(f.Name()); err != nil {
		return err
	}
	return os.Rename(f.Name(), output)
}
