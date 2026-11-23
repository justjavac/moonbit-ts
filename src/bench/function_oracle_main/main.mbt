///|
fn goal(value : String) -> @ts.SourceType {
  match value {
    "script" => Script
    "module" => Module
    "commonjs" => CommonJs
    _ => abort("unregistered source goal")
  }
}

///|
/// Record every original acceptance and adapter result, including failures.
async fn main {
  let probe = @env.args()[1:] == ["probe"]
  guard @json.parse(
      @fs.read_file("third_party/yuku_functions/manifest.json").text(),
    )
    is {
      "commit": String(commit),
      "cases": Array(cases),
      "deferred": Array(deferred),
      ..
    } else {
    abort("missing original function-stage references")
  }
  let records : Array[Json] = []
  let mut acceptance_matches = 0
  let mut shape_checks = 0
  let mut shape_required = 0
  let mut round_trips = 0
  let mut negatives = 0
  let mut exact_negative_spans = 0
  let mut exact_negative_programs = 0
  for entry in cases {
    guard entry
      is {
        "source": String(path),
        "snapshot": String(snapshot),
        "source_type": String(original_goal),
        "shape_source_type": String(shape_goal),
        "native_expected_accepted": native_expected,
        "expected_accepted": original_expected,
        "compatibility": String(compatibility),
        ..
      } else {
      abort("invalid original function-stage entry")
    }
    let source = @ts.SourceText(
      @fs.read_file(path).binary(),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    source.validate_utf8()
    let expected = @exprcheck.byte_snapshot(
      source,
      @json.parse(@fs.read_file(snapshot).text()),
    )
    let result = @ts.parse(
      source,
      lang=JavaScript,
      source_type=goal(original_goal),
      tokens=true,
      resource_management=Tc39V1,
    )
    result.tree.validate()
    let accepted = !result.has_errors()
    let acceptance_match = @json.to_json(accepted) == native_expected
    if acceptance_match {
      acceptance_matches += 1
    }
    let diagnostics : Array[Json] = []
    let errors : Array[Json] = []
    for diagnostic in result.diagnostics() {
      assert_true(source.slice(diagnostic.span) is Some(_))
      diagnostics.push({
        "code": diagnostic.code.id(),
        "start": diagnostic.span.start,
        "end": diagnostic.span.end,
      })
    }
    for index in 0..<result.tree.node_count() {
      let id = @ts.NodeId::from_index(index).unwrap()
      if result.tree.kind(id) == ErrorNode {
        errors.push({
          "index": index,
          "span": result.tree.span(id),
          "flags": result.tree.flags(id),
        })
      }
    }
    let shapes : Array[Json] = []
    let mut recovery : Json = @json.null
    if original_expected is False {
      negatives += 1
      guard expected
        is {
          "program": program,
          "diagnostics": Array(expected_diagnostics),
          ..
        } else {
        abort("negative snapshot is incomplete")
      }
      let expected_spans : Array[Json] = []
      for diagnostic in expected_diagnostics {
        guard diagnostic
          is { "severity": String("error"), "start": start, "end": end, .. } else {
          abort("negative snapshot diagnostic is incomplete")
        }
        expected_spans.push({ "start": start, "end": end })
      }
      let actual_spans : Array[Json] = []
      for diagnostic in result.diagnostics() {
        actual_spans.push({
          "start": diagnostic.span.start,
          "end": diagnostic.span.end,
        })
      }
      let same_spans = expected_spans == actual_spans
      if same_spans {
        exact_negative_spans += 1
      }
      let mut difference = ""
      let same_program = try
        @exprcheck.verify_recovery_program(result, program)
      catch {
        error => {
          difference = "\{Repr(error)}"
          false
        }
      } noraise {
        _ => true
      }
      if same_program {
        exact_negative_programs += 1
      }
      recovery = {
        "expected_diagnostic_spans": expected_spans,
        "actual_diagnostic_spans": actual_spans,
        "exact_diagnostic_span_sequence": same_spans,
        "exact_original_recovery_program": same_program,
        "program_difference": difference,
        "boundary": "Original negative AST and diagnostics are checked and preserved. Recovery programs and cascade diagnostics may differ from the pinned upstream implementation; explicit native source/AST/table/frame/anchor and budget tests define the local contract. A difference is recorded, never relabeled as an exact whole-tree match.",
      }
    }
    if original_expected is True {
      for tokens in [false, true] {
        shape_required += 1
        let parsed = @ts.parse(
          source,
          lang=JavaScript,
          source_type=goal(shape_goal),
          tokens~,
          resource_management=Tc39V1,
        )
        let mut error_text = ""
        let verified = try
          @exprcheck.verify_generated_snapshot(parsed, expected)
        catch {
          error => {
            error_text = "\{Repr(error)}"
            false
          }
        } noraise {
          _ => true
        }
        if verified {
          shape_checks += 1
          for compact in [false, true] {
            let output = @ts.print(
              parsed.tree,
              comments=parsed.comments(),
              compact~,
            )
            let again = @ts.parse(
              source.revise(output).unwrap(),
              lang=JavaScript,
              source_type=goal(shape_goal),
              resource_management=Tc39V1,
            )
            assert_false(again.has_errors(), msg=path)
            again.tree.validate()
            assert_eq(
              again.tree.node_count(),
              parsed.tree.node_count(),
              msg=path,
            )
            @exprcheck.verify_round_trip(parsed, again)
            assert_eq(
              @ts.print(again.tree, comments=again.comments(), compact~),
              output,
              msg=path,
            )
            round_trips += 1
          }
        }
        shapes.push({
          "tokens": tokens,
          "verified": verified,
          "error": error_text,
          "nodes": parsed.tree.node_count(),
        })
      }
    }
    records.push({
      "source": path,
      "snapshot": snapshot,
      "source_type": original_goal,
      "shape_source_type": shape_goal,
      "source_bytes": source.length(),
      "original_expected_accepted": original_expected,
      "native_expected_accepted": native_expected,
      "actual_accepted": accepted,
      "acceptance_match": acceptance_match,
      "diagnostics": diagnostics,
      "error_nodes": errors,
      "shape_checks": shapes,
      "negative_recovery": recovery,
      "compatibility": compatibility,
    })
  }
  println(
    (
      {
        "task": "P2-03.07",
        "backend": "native",
        "commit": commit,
        "probe": probe,
        "pairs": cases.length(),
        "deferred_class_pairs": deferred.length(),
        "acceptance_matches": acceptance_matches,
        "shape_checks": shape_checks,
        "shape_required": shape_required,
        "round_trips": round_trips,
        "original_negative_pairs": negatives,
        "exact_negative_diagnostic_span_sequences": exact_negative_spans,
        "exact_negative_recovery_programs": exact_negative_programs,
        "records": records,
      } : Json).stringify(),
  )
  if !probe {
    assert_eq(
      acceptance_matches,
      cases.length(),
      msg="original/native syntax expectations differ",
    )
    assert_eq(
      shape_checks,
      shape_required,
      msg="complete function-stage AST adapter required",
    )
  }
}
