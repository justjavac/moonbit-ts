///|
fn without_comments(value : Json) -> Json {
  match value {
    Object(fields) => {
      let result : Map[String, Json] = Map([])
      for key, child in fields {
        if key != "comments" {
          result[key] = without_comments(child)
        }
      }
      Json::object(result)
    }
    Array(children) => Json::array(children.map(without_comments))
    _ => value
  }
}

///|
fn acceptance(
  source : String,
  category : String,
  profile : Int32,
  goal : String,
) -> Bool? {
  if category is ("P3 dependency" | "P4 dependency") {
    return None
  }
  // This whole input contains only dynamic calls, which all three goals permit.
  if source.has_suffix("/import-phase-call-options.module.js") {
    return Some(profile == 2)
  }
  if goal != "module" {
    return Some(false)
  }
  if category == "standard positive" {
    return Some(true)
  }
  if category == "standard negative" {
    return Some(false)
  }
  Some(
    if source.has_suffix("/import-defer-original.module.js") ||
      source.has_suffix("/import-source-from-binding.module.js") {
      profile != 0
    } else {
      false
    },
  )
}

///|
fn verify_policy_expectations() -> Unit raise {
  for goal in ["module", "script", "commonjs"] {
    for profile in 0..<3 {
      assert_eq(
        acceptance(
          "/import-phase-call-options.module.js", "proposal", profile, goal,
        ),
        Some(profile == 2),
      )
      assert_eq(
        acceptance(
          "/import-defer-original.module.js", "proposal", profile, goal,
        ),
        Some(goal == "module" && profile != 0),
      )
      assert_eq(
        acceptance(
          "/import-source-from-binding.module.js", "proposal", profile, goal,
        ),
        Some(goal == "module" && profile != 0),
      )
    }
  }
  println("module-whole-registry independent-goal-policy-checks=27")
}

///|
fn program_for_goal(program : Json, goal : String) -> Json {
  guard program is Object(fields) else {
    abort("whole upstream Program must be an object")
  }
  let result : Map[String, Json] = Map([])
  for key, value in fields {
    result[key] = if key == "sourceType" {
      @json.to_json(if goal == "module" { "module" } else { "script" })
    } else {
      value
    }
  }
  Json::object(result)
}

///|
/// Verify every whole registered input and retain dependency observations separately.
async fn main {
  if @env.args()[1:] is ["--export-engine", path] {
    export_engine_cases(path)
    return
  }
  guard @env.args()[1:] is [path] else {
    abort("module_oracle_main <new-report.json>")
  }
  verify_policy_expectations()
  assert_false(@fs.exists(path))
  let registry_path = "third_party/module_registry.json"
  guard @json.parse(@fs.read_file(registry_path).text())
    is { "complete_sources": Number(16.0, ..), "cases": Array(cases), .. } else {
    abort("complete module registry absent")
  }
  let records : Array[Json] = []
  let mut exact = 0
  let mut negatives = 0
  let mut dependencies = 0
  let mut trips = 0
  for registration in cases {
    guard registration
      is {
        "source": String(source_path),
        "snapshot": String(snapshot_path),
        "category": String(category),
        ..
      } else {
      abort("module source registration incomplete")
    }
    let bytes = @fs.read_file(source_path).binary()
    let source = @ts.SourceText(
      bytes,
      file_id=@ts.FileId::from_index(records.length()).unwrap(),
    )
    let original = @json.parse(@fs.read_file(snapshot_path).text())
    let expected = @exprcheck.byte_snapshot(source, original)
    guard expected
      is { "program": program, "comments": comments, "diagnostics": _, .. } else {
      abort("complete expected module tables absent")
    }
    let observations : Array[Json] = []
    for profile in 0..<3 {
      let source_phase : @ts.SourcePhaseImports = match profile {
        0 => Disabled
        1 => Tc39V1
        _ => YukuV1
      }
      let deferred_imports : @ts.DeferredImports = if profile == 0 {
        Disabled
      } else {
        Tc39V1
      }
      let import_assertions : @ts.ImportAssertions = if profile == 0 {
        Disabled
      } else {
        Legacy2021
      }
      for
        (goal, source_type) in [
          ("module", @ts.SourceType::Module),
          ("script", Script),
          ("commonjs", CommonJs),
        ] {
        let wanted = acceptance(source_path, category, profile, goal)
        for collect in [false, true] {
          let goal_program = program_for_goal(program, goal)
          let reference : Json = {
            "program": if collect {
              goal_program
            } else {
              without_comments(goal_program)
            },
            "comments": if collect {
              comments
            } else {
              Json::array([])
            },
            "diagnostics": [],
          }
          for preserve_parens in [false, true] {
            for tokens in [false, true] {
              let result = @ts.parse(
                source,
                lang=JavaScript,
                source_type~,
                source_phase~,
                deferred_imports~,
                import_assertions~,
                preserve_parens~,
                tokens~,
                comments=if collect { Collect } else { Skip },
              )
              errdefer println(
                "whole module registry \{source_path} profile=\{profile} goal=\{goal}",
              )
              result.tree.validate()
              assert_false(result.diagnostics().any(d => d.code == InvalidAst))
              assert_eq(result.source_type, source_type)
              assert_eq(result.source_phase, source_phase)
              assert_eq(result.deferred_imports, deferred_imports)
              assert_eq(result.import_assertions, import_assertions)
              assert_eq(result.tokens().is_empty(), !tokens)
              if !collect {
                assert_true(result.comments().is_empty())
              }
              for diagnostic in result.diagnostics() {
                assert_true(source.slice(diagnostic.span) is Some(_))
              }
              match wanted {
                Some(true) => {
                  assert_false(
                    result.has_errors(),
                    msg="\{Repr(result.diagnostics())}",
                  )
                  @exprcheck.verify_generated_snapshot(result, reference)
                  exact += 1
                  if !tokens {
                    for compact in [false, true] {
                      let output = @ts.print(
                        result.tree,
                        compact~,
                        comments=result.comments(),
                      )
                      let again = @ts.parse(
                        source.revise(output).unwrap(),
                        lang=JavaScript,
                        source_type~,
                        source_phase~,
                        deferred_imports~,
                        import_assertions~,
                        preserve_parens~,
                        comments=if collect { Collect } else { Skip },
                      )
                      @exprcheck.verify_round_trip(result, again)
                      assert_eq(
                        @ts.print(
                          again.tree,
                          compact~,
                          comments=again.comments(),
                        ),
                        output,
                      )
                      trips += 1
                    }
                  }
                }
                Some(false) => {
                  assert_true(result.has_errors())
                  negatives += 1
                }
                None => dependencies += 1
              }
              observations.push({
                "goal": goal,
                "profile": profile,
                "collect": collect,
                "preserve_parens": preserve_parens,
                "tokens": tokens,
                "expected_acceptance": match wanted {
                  Some(value) => @json.to_json(value)
                  None => @json.null
                },
                "actual_acceptance": !result.has_errors(),
                "full_snapshot_verified": wanted == Some(true),
                "dependency_completed": false,
                "nodes": result.tree.node_count(),
                "diagnostics": result.diagnostics(),
              })
            }
          }
        }
      }
    }
    records.push({
      "registration": registration,
      "complete_source": @fs.read_file(source_path).text(),
      "complete_upstream_snapshot": original,
      "observations": observations,
    })
  }
  assert_eq(exact + negatives + dependencies, 16 * 3 * 3 * 8)
  assert_eq(dependencies, 3 * 3 * 3 * 8)
  let report : Json = {
    "task": "P2-05.05",
    "backend": "native",
    "registry": registry_path,
    "complete_sources": cases.length(),
    "policy_observations": exact + negatives + dependencies,
    "exact_checks": exact,
    "negative_policy_checks": negatives,
    "dependency_policy_observations": dependencies,
    "semantic_round_trips": trips,
    "records": records,
    "passed": true,
    "boundary": "All16 full original sources and22 old registrations, three goals/profiles and collector/parens/token policies. P3/P4 inputs are observed with diagnostics and valid owning trees but are not claimed complete. Positive expectations use immutable original snapshots and independently converted byte spans; no sliced fixtures, execution, linking or resolve.",
  }
  @fs.write_file(path, report.stringify(indent=2), create_mode=CreateNew)
  println(
    "module-whole-registry sources=16 policy-observations=\{exact + negatives + dependencies} exact-checks=\{exact} negative-policies=\{negatives} dependency-observations=\{dependencies} semantic-round-trips=\{trips}",
  )
}
