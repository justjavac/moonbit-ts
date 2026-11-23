///|
fn goal(value : String) -> @ts.SourceType {
  match value {
    "script" => Script
    "module" => Module
    "commonjs" => CommonJs
    _ => abort("unknown class goal")
  }
}

///|
/// Preserve every whole reference and all explicit target/engine/recovery differences.
async fn main {
  let (probe, path) = match @env.args()[1:] {
    ["--probe", path] => (true, path)
    [path] => (false, path)
    _ => abort("class_oracle_main [--probe] <new-report.json>")
  }
  assert_false(@fs.exists(path))
  guard @json.parse(
      @fs.read_file("third_party/yuku_class_stage/manifest.json").text(),
    )
    is {
      "cases": Array(cases),
      "deferred": Array(deferred),
      "commit": String(commit),
      ..
    } else {
    abort("missing class stage references")
  }
  guard @json.parse(@fs.read_file("docs/evidence/p2-04-05-before.json").text())
    is { "records": Array(before), .. } else {
    abort("missing real native/Node baseline")
  }
  let records : Array[Json] = []
  let mut accepted = 0
  let mut matches = 0
  let mut shapes = 0
  let mut required_shapes = 0
  let mut round_trips = 0
  let mut negative_policy_checks = 0
  let mut complete_local_program_checks = 0
  for entry in cases {
    guard entry
      is {
        "source": String(source_path),
        "snapshot": String(snapshot_path),
        "source_type": String(source_goal),
        "resource_management": String(profile),
        "upstream_accepted": original_acceptance,
        ..
      } else {
      abort("invalid class source entry")
    }
    let source = @ts.SourceText(
      @fs.read_file(source_path).binary(),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    let expected = @exprcheck.byte_snapshot(
      source,
      @json.parse(@fs.read_file(snapshot_path).text()),
    )
    let resource_management : @ts.ResourceManagement = if profile == "tc39-v1" {
      Tc39V1
    } else {
      Disabled
    }
    let prefix_exception = source_path.has_suffix(
      "class-async-line-terminator.js",
    )
    let mut baseline : Json = @json.null
    for item in before {
      if item is { "source": String(path), .. } && path == source_path {
        baseline = item
        break
      }
    }
    guard baseline
      is { "node_syntax": { "exit_code": Number(node_code, ..), .. }, .. } else {
      abort("missing independent class syntax")
    }
    let wanted = prefix_exception || node_code == 0.0
    let parsed = @ts.parse(
      source,
      lang=JavaScript,
      source_type=goal(source_goal),
      resource_management~,
      tokens=true,
    )
    parsed.tree.validate()
    let actual = !parsed.has_errors()
    if actual {
      accepted += 1
    }
    if actual == wanted {
      matches += 1
    }
    let shape_records : Array[Json] = []
    if wanted {
      for tokens in [false, true] {
        required_shapes += 1
        let result = @ts.parse(
          source,
          lang=JavaScript,
          source_type=goal(source_goal),
          resource_management~,
          tokens~,
        )
        let mut difference = ""
        let matched = try
          @exprcheck.verify_generated_snapshot(result, expected)
        catch {
          error => {
            difference = "\{Repr(error)}"
            false
          }
        } noraise {
          _ => true
        }
        if matched {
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
              source_type=goal(source_goal),
              resource_management~,
            )
            @exprcheck.verify_round_trip(result, again)
            assert_eq(
              @ts.print(again.tree, comments=again.comments(), compact~),
              output,
            )
            round_trips += 1
          }
        }
        shape_records.push({
          "tokens": tokens,
          "matched": matched,
          "difference": difference,
          "nodes": result.tree.node_count(),
        })
      }
    }
    let recovery : Json = if !actual {
      guard expected
        is {
          "program": program,
          "diagnostics": Array(original_diagnostics),
          ..
        } else {
        abort("missing complete negative reference")
      }
      let spans : Array[Json] = []
      for diagnostic in parsed.diagnostics() {
        spans.push({ "code": diagnostic.code.id(), "span": diagnostic.span })
      }
      let mut difference = ""
      let matched = try
        @exprcheck.verify_recovery_program(parsed, program)
      catch {
        error => {
          difference = "\{Repr(error)}"
          false
        }
      } noraise {
        _ => true
      }
      let static_difference = source_path.has_suffix(
        "class-static-block-await-context.js",
      )
      if static_difference {
        @exprcheck.verify_statement_snapshot(parsed, expected, target_diagnostics=[
          (
            @diagnostics.Code::InvalidStaticAwait,
            @source.Span::{ start: 25, end: 30, },
          ),
        ])
      }
      let contracts : Array[Json] = []
      for tokens in [false, true] {
        for preserve_parens in [false, true] {
          for comments in [@ts.CommentPolicy::Collect, Skip] {
            let recovered = @ts.parse(
              source,
              lang=JavaScript,
              source_type=goal(source_goal),
              resource_management~,
              tokens~,
              preserve_parens~,
              comments~,
            )
            let contract = verify_negative_contract(
              recovered, source_path, expected,
            )
            if contract is { "independent_complete_local_program": True, .. } {
              complete_local_program_checks += 1
            }
            negative_policy_checks += 1
            contracts.push({
              "tokens": tokens,
              "preserve_parens": preserve_parens,
              "collect_comments": comments == Collect,
              "contract": contract,
            })
          }
        }
      }
      {
        "original_diagnostics": original_diagnostics,
        "target_diagnostics": spans,
        "whole_original_program_matched": matched,
        "program_difference": difference,
        "explicit_static_await_difference_matched": static_difference,
        "local_policies": contracts,
      }
    } else {
      @json.null
    }
    records.push({
      "source": source_path,
      "snapshot": snapshot_path,
      "source_bytes": source.length(),
      "source_type": source_goal,
      "resource_management": profile,
      "original_accepted": original_acceptance,
      "target_expected_accepted": wanted,
      "actual_accepted": actual,
      "acceptance_matched": wanted == actual,
      "diagnostics": parsed.diagnostics().to_owned(),
      "shape_checks": shape_records,
      "recovery": recovery,
      "engine_difference": if prefix_exception {
        @json.to_json(
          "Node v24.1 rejects escaped get/set across newline; complete Yuku snapshot and nonexecuting Bun 1.3.11 transpilation accept fields followed by methods. The target keeps the explicit raw-prefix/ASI contract.",
        )
      } else {
        @json.null
      },
    })
  }
  let report : Json = {
    "task": "P2-04.05",
    "backend": "native",
    "baseline_commit": "9630846",
    "commit": commit,
    "probe": probe,
    "complete_sources": cases.length(),
    "deferred_dependencies": deferred.length(),
    "accepted": accepted,
    "acceptance_matches": matches,
    "shape_checks": shapes,
    "shape_required": required_shapes,
    "round_trips": round_trips,
    "negative_policy_checks": negative_policy_checks,
    "complete_local_program_checks": complete_local_program_checks,
    "records": records,
    "deferred": deferred,
    "boundary": "Every original class source and reference table is retained whole. Positive fields/spans/comments/roles compare fully. Ten negative sources check exact code/span/severity/parameters and every source-valid node range under eight policies; three compare a complete independently projected local program, while all original recovery differences remain explicit. Separate native tests verify anchors/frames/budgets/transactions. Module/proposal/TypeScript/binding dependencies remain mandatory later work.",
  }
  @fs.write_file(path, report.stringify(indent=2), create_mode=CreateNew)
  if !probe {
    assert_eq(matches, cases.length())
    assert_eq(shapes, required_shapes)
    assert_eq(negative_policy_checks, 80)
    assert_eq(complete_local_program_checks, 24)
  }
  println(
    "class-stage-fixed sources=\{cases.length()} acceptance=\{matches} shapes=\{shapes}/\{required_shapes} round-trips=\{round_trips} negative-policies=\{negative_policy_checks} complete-local-programs=\{complete_local_program_checks} deferred=\{deferred.length()}",
  )
}
