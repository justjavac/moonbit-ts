///|
fn issues(result : @ts.ParseResult) -> Array[Json] {
  result
  .diagnostics()
  .map(issue => {
    let parameters : Array[Json] = issue
      .parameters()
      .map(parameter => {
        match parameter {
          Number(value) => @json.to_json(value)
          Text(value) => @json.to_json(value)
        }
      })
    (
      {
        "code": issue.code.id(),
        "start": issue.span.start,
        "end": issue.span.end,
        "parameters": parameters,
      } : Json)
  })
}

///|
/// Compare whole immutable upstream programs and explicitly record recovery differences.
async fn references(destination : String) -> Unit {
  assert_false(@fs.exists(destination))
  let base = "third_party/regexp/yuku/test/parser/misc/js/"
  let records : Array[Json] = []
  let mut shapes = 0
  let mut round_trips = 0
  for name in ["regex-after-arrow-function", "regexp-literal-flag-errors"] {
    let path = base + name + ".js"
    let snapshot = base + "snapshots/" + name + ".snapshot.json"
    let source = @ts.SourceText(
      @fs.read_file(path).binary(),
      file_id=@ts.FileId::from_index(42).unwrap(),
      generation=@ts.Generation::from_raw(73UL),
    )
    let expected = @exprcheck.byte_snapshot(
      source,
      @json.parse(@fs.read_file(snapshot).text()),
    )
    guard expected
      is { "program": program, "diagnostics": Array(upstream_issues), .. } else {
      abort("whole original snapshot absent")
    }
    for collect in [false, true] {
      for tokens in [false, true] {
        let result = @ts.parse(
          source,
          lang=JavaScript,
          source_type=Script,
          comments=if collect { Collect } else { Skip },
          tokens~,
        )
        result.tree.validate()
        let mut difference = ""
        let mut exact_spans = true
        let mut exact_program = false
        let mut fixed_points = 0
        if upstream_issues.is_empty() {
          assert_false(result.has_errors(), msg=path)
          exact_program = try {
            @exprcheck.verify_statement_snapshot(result, expected)
            true
          } catch {
            error => {
              difference = "\{Repr(error)}"
              false
            }
          }
          if exact_program {
            shapes += 1
            for compact in [false, true] {
              let output = @ts.print(
                result.tree,
                comments=result.comments(),
                compact~,
              )
              let again = @ts.parse(
                source.revise(output).unwrap(),
                lang=JavaScript,
                source_type=Script,
              )
              @exprcheck.verify_round_trip(result, again)
              assert_eq(
                @ts.print(again.tree, comments=again.comments(), compact~),
                output,
              )
              fixed_points += 1
              round_trips += 1
            }
          }
        } else {
          assert_true(result.has_errors(), msg=path)
          assert_eq(upstream_issues.length(), 5)
          assert_eq(result.diagnostics().length(), 5)
          let flag_spans : Array[@ts.Span] = [
            { start: 16, end: 18, },
            { start: 40, end: 42, },
            { start: 64, end: 67, },
            { start: 88, end: 90, },
            { start: 109, end: 111, },
          ]
          for index, issue in result.diagnostics() {
            assert_eq(issue.code, InvalidRegExpFlags)
            assert_eq(issue.span, flag_spans[index])
            assert_eq(issue.parameters().length(), 0)
            guard upstream_issues[index] is { "start": start, "end": end, .. } else {
              abort("original negative span absent")
            }
            exact_spans = exact_spans &&
              start == @json.to_json(issue.span.start) &&
              end == @json.to_json(issue.span.end)
          }
          exact_program = try {
            @exprcheck.verify_recovery_program(result, program)
            true
          } catch {
            error => {
              difference = "\{Repr(error)}"
              false
            }
          }
          let root = result.tree.root()
          let tail = result.tree.child_at(
            root,
            result.tree.child_count(root) - 1,
          )
          guard result.tree.data(tail) is VariableStatement(Const, declarations) else {
            abort("whole negative source lost following declaration")
          }
          assert_eq(declarations.length(), 1)
          let declaration = result.tree.list_at(declarations, 0)
          guard result.tree.data(declaration)
            is VariableDeclarator(binding, Some(value)) else {
            abort("negative tail payload absent")
          }
          assert_eq(result.tree.raw_text(binding), b"after"[:])
          assert_eq(result.tree.raw_text(value), b"1"[:])
        }
        records.push({
          "source": path,
          "snapshot": snapshot,
          "source_type": "Script",
          "collect": collect,
          "tokens": tokens,
          "nodes": result.tree.node_count(),
          "exact_original_program": exact_program,
          "program_difference": difference,
          "exact_original_diagnostic_spans": exact_spans,
          "original_diagnostics": upstream_issues,
          "native_diagnostics": issues(result),
          "round_trips": fixed_points,
          "recovery_policy": if upstream_issues.is_empty() {
            "exact positive AST"
          } else {
            "Invalid flag run is one Unknown token and source-backed ErrorNode; diagnostic covers whole suffix. Upstream retains five invalid RegExp literals and reports only offending byte. Native whole tail and exact suffix spans are independently checked."
          },
        })
        @fs.write_file(
          destination,
          (
            {
              "task": "P2-06.07",
              "complete_sources": 2,
              "records": records,
              "exact_positive_shapes": shapes,
              "round_trips": round_trips,
            } : Json).stringify(indent=2),
        )
      }
    }
  }
  assert_eq(records.length(), 8)
  assert_eq(shapes, 4)
  assert_eq(round_trips, 8)
  println(
    "Whole original regexp references: 2 sources / 8 policies / 4 positive ASTs / 8 round trips; negative recovery differences recorded",
  )
}
