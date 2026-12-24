///|
fn parse_context(
  text : @ts.SourceText,
  goal : @ts.SourceType,
  retain : Bool,
  profile : ProbeProfile,
) -> @ts.ParseResult {
  @ts.parse(
    text,
    lang=JavaScript,
    source_type=goal,
    resource_management=if profile is ResourceManagement {
      Tc39V1
    } else {
      Disabled
    },
    source_phase=match profile {
      Tc39ModulePhases => Tc39V1
      YukuModulePhases => YukuV1
      _ => Disabled
    },
    deferred_imports=if profile is (Tc39ModulePhases | YukuModulePhases) {
      Tc39V1
    } else {
      Disabled
    },
    import_assertions=if profile is LegacyAssertions {
      Legacy2021
    } else {
      Disabled
    },
    preserve_parens=retain,
    tokens=retain,
  )
}

///|
fn round_trip(
  result : @ts.ParseResult,
  retain : Bool,
  profile : ProbeProfile,
) -> Unit raise {
  let output = @ts.print(result.tree, comments=result.comments(), compact=true)
  let source = result.source().revise(output[:]).unwrap()
  let parsed = parse_context(source, result.source_type, retain, profile)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  @exprcheck.verify_round_trip(result, parsed)
}

///|
fn check_structure(
  plain : @ts.ParseResult,
  retained : @ts.ParseResult,
  profile : ProbeProfile,
) -> Unit raise {
  assert_eq(plain.has_errors(), retained.has_errors())
  for result in [plain, retained] {
    result.tree.validate()
    for issue in result.diagnostics() {
      assert_false(issue.code == InvalidAst)
      assert_true(result.source().slice(issue.span) is Some(_))
    }
  }
  if !plain.has_errors() {
    round_trip(plain, false, profile)
    round_trip(retained, true, profile)
  }
}

///|
fn report_case(
  name : String,
  spelling : String,
  goal_name : String,
  expected : Bool,
  index : Int32,
  snapshot? : Json,
  preserve_parens~ : Bool = true,
  profile~ : ProbeProfile = Standard,
  witness? : CaseWitness,
) -> Json {
  let goal : @ts.SourceType = match goal_name {
    "Script" => Script
    "Module" => Module
    "CommonJs" => CommonJs
    _ => abort("unknown fixture source goal")
  }
  let input = @ts.SourceText(
    @utf8.encode(spelling)[:],
    file_id=@ts.FileId::from_index(index).unwrap(),
  )
  let plain = parse_context(input, goal, false, profile)
  let retained = parse_context(input, goal, true, profile)
  let checked : Json = try {
    check_structure(plain, retained, profile)
    if witness is Some(witness) {
      check_witness(plain, witness)
      check_witness(retained, witness)
    }
    @json.null
  } catch {
    error => @json.to_json("\{Repr(error)}")
  }
  let snapshot_check : Json = match snapshot {
    Some(snapshot) if expected && !plain.has_errors() && !retained.has_errors() =>
      try {
        let actual = if preserve_parens { retained } else { plain }
        let bytes = @exprcheck.byte_snapshot(input, snapshot)
        @exprcheck.verify_statement_snapshot(actual, bytes)
        @json.to_json(true)
      } catch {
        error => @json.to_json("\{Repr(error)}")
      }
    _ => @json.null
  }
  {
    "name": name,
    "source": spelling,
    "source_type": goal_name,
    "profile": "\{Repr(profile)}",
    "expected_accepted": expected,
    "native_accepted": !plain.has_errors(),
    "native_retained_accepted": !retained.has_errors(),
    "diagnostics": plain.diagnostics(),
    "retained_diagnostics": retained.diagnostics(),
    "structural_error": checked,
    "snapshot_check": snapshot_check,
  }
}

///|
fn context_matrix() -> Json {
  let records : Array[Json] = []
  let goals = [
    ("Script", @ts.SourceType::Script),
    ("Module", @ts.SourceType::Module),
    ("CommonJs", @ts.SourceType::CommonJs),
  ]
  for (name, spelling, expected) in contexts {
    for (goal_name, goal) in goals {
      records.push(
        report_case(
          name,
          spelling,
          goal_name,
          expected.accepts(goal),
          records.length(),
        ),
      )
    }
  }
  { "backend": "native", "corpus": "contexts", "records": records }
}

///|
async fn locked_yuku(path : String, extensions~ : Bool = false) -> Json {
  guard @json.parse(@fs.read_file(path).text())
    is {
      "commit": String("f215d1f25322751162ec46219dfde5c7314396c4"),
      "cases": Array(cases),
      ..
    } else {
    abort("expected the locked Yuku JS corpus")
  }
  assert_eq(cases.length(), 109)
  if extensions {
    return extension_matrix(cases)
  }
  let records = cases.mapi((index, entry) => {
    guard entry
      is {
        "path": String(name),
        "source": String(source),
        "source_type": String(goal),
        "upstream_accepted": True
        | False as accepted,
        "preserve_parens": True
        | False as parens,
        "snapshot": snapshot,
        ..
      } else {
      abort("incomplete locked corpus case")
    }
    report_case(
      name,
      source,
      goal,
      accepted is True,
      index,
      snapshot~,
      preserve_parens=parens is True,
    )
  })
  { "backend": "native", "corpus": "locked-yuku-defaults", "records": records }
}

///|
async fn main {
  let report = match @env.args()[1:] {
    [] => context_matrix()
    ["--composition"] => composition_matrix()
    ["--locked-yuku", path] => locked_yuku(path)
    ["--locked-extensions", path] => locked_yuku(path, extensions=true)
    _ =>
      abort(
        "js_g2_main [--composition | --locked-yuku|--locked-extensions <registry.json>]",
      )
  }
  println(report.stringify())
}
