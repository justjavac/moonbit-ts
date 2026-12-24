// Build inside the pinned TypeScript Go source tree so its parser is accessible.
package main

import (
	"encoding/json"
	"fmt"
	"hash/fnv"
	"os"
	"strconv"

	"github.com/microsoft/typescript-go/internal/ast"
	"github.com/microsoft/typescript-go/internal/core"
	"github.com/microsoft/typescript-go/internal/parser"
	"github.com/microsoft/typescript-go/internal/tspath"
)

func main() {
	if len(os.Args) != 4 && !(len(os.Args) == 5 && os.Args[4] == "script") {
		panic("usage: compare-ts7 <file> <batch> <samples> [script]")
	}
	file := os.Args[1]
	batch, batchErr := strconv.Atoi(os.Args[2])
	samples, sampleErr := strconv.Atoi(os.Args[3])
	if batchErr != nil || sampleErr != nil || batch <= 0 || samples <= 0 {
		panic("invalid sample arguments")
	}
	bytes, err := os.ReadFile(file)
	if err != nil {
		panic(err)
	}
	source := string(bytes)
	hash := fnv.New64a()
	_, _ = hash.Write(bytes)
	fileName := tspath.GetNormalizedAbsolutePath(file, "/")
	opts := ast.SourceFileParseOptions{
		FileName: fileName,
		Path:     tspath.ToPath(fileName, "/", false),
		ExternalModuleIndicatorOptions: ast.ExternalModuleIndicatorOptions{
			Force: len(os.Args) == 4,
		},
	}
	kind := core.GetScriptKindFromFileName(fileName)
	parse := func() int {
		tree := parser.ParseSourceFile(opts, source, kind)
		if d := tree.Diagnostics(); len(d) > 0 {
			panic(fmt.Sprintf("parse reported %d diagnostics", len(d)))
		}
		return len(tree.Statements.Nodes)
	}
	items := parse()
	clock := newClock()
	elapsed := make([]float64, 0, samples)
	for i := 0; i < 20+samples; i++ {
		start := clock.now()
		total := 0
		for j := 0; j < batch; j++ {
			total += parse()
		}
		duration := clock.elapsedMicros(start)
		if total != batch*items {
			panic("root statement count changed")
		}
		if i >= 20 {
			elapsed = append(elapsed, duration/float64(batch))
		}
	}
	if err := json.NewEncoder(os.Stdout).Encode(map[string]any{
		"engine": "ts7", "bytes": len(bytes),
		"input_fnv1a64": strconv.FormatUint(hash.Sum64(), 10),
		"root_items":    items, "batch": batch, "samples_us": elapsed,
	}); err != nil {
		panic(err)
	}
}
