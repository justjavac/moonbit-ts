///|
/// Verify complete locked module inputs, keeping strict proposal differences explicit.
async fn main {
  guard @env.args()[1:] is [path] else {
    abort("module_expression_oracle_main <new-report.json>")
  }
  assert_false(@fs.exists(path))
  let manifest_path = "third_party/yuku_imports/manifest.json"
  guard @json.parse(@fs.read_file(manifest_path).text())
    is {
      "cases": Array(cases),
      "deferred": Array(deferred),
      "commit": String(commit),
      ..
    } else {
    abort("complete module inputs missing")
  }
  assert_eq(commit, "f215d1f25322751162ec46219dfde5c7314396c4")
  let registrations : Array[Json] = []
  for registration in [..cases, ..deferred] {
    if registration is { "source": String(source), .. } &&
      (
        source.has_suffix("/import-defer-normal.module.js") ||
        registration is { "required_task": String("P2-05.04"), .. }
      ) {
      registrations.push(registration)
    }
  }
  assert_eq(registrations.length(), 6)
  let records : Array[Json] = []
  let mut exact = 0
  let mut rejected = 0
  let mut trips = 0
  for registration in registrations {
    guard registration
      is {
        "source": String(source_path),
        "snapshot": String(snapshot_path),
        "upstream_accepted": accepted,
        ..
      } else {
      abort("whole source registration incomplete")
    }
    let source = @ts.SourceText(
      @fs.read_file(source_path).binary(),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    let snapshot = @json.parse(@fs.read_file(snapshot_path).text())
    let expected = @exprcheck.byte_snapshot(source, snapshot)
    let observations : Array[Json] = []
    for source_phase in [@ts.SourcePhaseImports::Disabled, Tc39V1, YukuV1] {
      let deferred_imports : @ts.DeferredImports = if source_phase == Disabled {
        Disabled
      } else {
        Tc39V1
      }
      let import_assertions : @ts.ImportAssertions = if source_phase == Disabled {
        Disabled
      } else {
        Legacy2021
      }
      let native_expected = if source_phase == Disabled {
        source_path.has_suffix("/import-defer-normal.module.js")
      } else {
        accepted == @json.to_json(true) &&
        !(source_phase == Tc39V1 &&
        source_path.has_suffix("/import-phase-call-options.module.js"))
      }
      for preserve_parens in [false, true] {
        for tokens in [false, true] {
          let result = @ts.parse(
            source,
            lang=JavaScript,
            source_type=Module,
            source_phase~,
            deferred_imports~,
            import_assertions~,
            preserve_parens~,
            tokens~,
          )
          errdefer println(
            "whole module oracle \{source_path} \{Repr(source_phase)}",
          )
          result.tree.validate()
          assert_eq(
            !result.has_errors(),
            native_expected,
            msg="\{Repr(result.diagnostics())}",
          )
          if native_expected {
            @exprcheck.verify_generated_snapshot(result, expected)
            exact += 1
            for compact in [false, true] {
              let output = @ts.print(
                result.tree,
                compact~,
                comments=result.comments(),
              )
              let again = @ts.parse(
                source.revise(output).unwrap(),
                lang=JavaScript,
                source_type=Module,
                source_phase~,
                deferred_imports~,
                import_assertions~,
                preserve_parens~,
                tokens~,
              )
              @exprcheck.verify_round_trip(result, again)
              assert_eq(
                @ts.print(again.tree, compact~, comments=again.comments()),
                output,
              )
              trips += 1
            }
          } else {
            assert_false(result.diagnostics().any(d => d.code == InvalidAst))
            for diagnostic in result.diagnostics() {
              assert_true(source.slice(diagnostic.span) is Some(_))
            }
            rejected += 1
          }
          observations.push({
            "source_phase": match source_phase {
              Disabled => "off"
              Tc39V1 => "tc39-v1"
              YukuV1 => "yuku-v1"
            },
            "preserve_parens": preserve_parens,
            "tokens": tokens,
            "native_expected_acceptance": native_expected,
            "diagnostics": result.diagnostics(),
            "full_snapshot_verified": native_expected,
          })
        }
      }
    }
    records.push({
      "registration": registration,
      "complete_source": @fs.read_file(source_path).text(),
      "complete_upstream_snapshot": snapshot,
      "observations": observations,
    })
  }
  @fs.write_file(
    path,
    (
      {
        "task": "P2-05.04",
        "backend": "native",
        "commit": commit,
        "complete_sources": registrations.length(),
        "exact_checks": exact,
        "negative_policy_checks": rejected,
        "semantic_round_trips": trips,
        "records": records,
        "boundary": "Six complete immutable sources/snapshots, exact nodes/raw byte spans/roles/phases and comments. Strict source proposal deliberately rejects the complete Yuku options source; off profiles and originally invalid sources retain full diagnostics. No fixture execution or module resolve.",
      } : Json).stringify(indent=2),
    create_mode=CreateNew,
  )
  println(
    "module fixed oracle sources=6 exact=\{exact} negative-policies=\{rejected} semantic-round-trips=\{trips}",
  )
}
