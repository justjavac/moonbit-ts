///|
fn mixed_clauses(
  result : @parser.ParseResult,
  expected : ArrayView[String],
) -> Unit raise {
  let tree = result.tree
  guard tree.data(tree.root()) is Program(body, _, _) else {
    fail("mixed Program absent")
  }
  assert_eq(body.length(), expected.length())
  for index in 0..<body.length() {
    let node = tree.list_at(body, index)
    let attributes : @ast.ImportAttributes? = match tree.data(node) {
      ImportDeclaration(_, _, attributes)
      | ExportNamedDeclaration(_, _, _, attributes)
      | ExportAllDeclaration(_, _, attributes) => Some(attributes)
      _ => None
    }
    assert_eq(
      match attributes {
        Some(Absent) => "absent"
        Some(Present(_)) => "with"
        Some(LegacyAssert(_)) => "assert"
        None => "none"
      },
      expected[index],
      msg="mixed attribute syntax at body index \{index}",
    )
  }
}

///|
test "mixed independent Program covers all import export families phases islands comments and goals" {
  let cases = @modulemodel.generate_mixed(5205UL)
  assert_eq(cases.length(), 1890)
  let distinct : Map[String, Unit] = Map([])
  let covered : Map[String, Unit] = Map([])
  let mut exact = 0
  let mut trips = 0
  let mut negative_goals = 0
  let mut present_zero = 0
  for index, case in cases {
    distinct[@utf8.decode(case.source)] = ()
    covered["\{case.import_family}:\{case.export_family}:\{case.variant}:\{case.profile}"] = ()
    let source = @source.SourceText(
      case.source,
      file_id=@source.FileId::from_index(index).unwrap(),
    )
    let source_phase : @parser.SourcePhaseImports = match case.profile {
      0 => Disabled
      1 => Tc39V1
      _ => YukuV1
    }
    let deferred_imports : @parser.DeferredImports = if case.profile == 0 {
      Disabled
    } else {
      Tc39V1
    }
    let import_assertions : @parser.ImportAssertions = if case.profile == 0 {
      Disabled
    } else {
      Legacy2021
    }
    for preserve_parens in [false, true] {
      for tokens in [false, true] {
        for collect in [false, true] {
          let result = @parser.parse(
            source,
            lang=JavaScript,
            source_type=Module,
            source_phase~,
            deferred_imports~,
            import_assertions~,
            preserve_parens~,
            tokens~,
            comments=if collect { Collect } else { Skip },
          )
          errdefer println(
            "mixed case=\{index} import=\{case.import_family} export=\{case.export_family} variant=\{case.variant} profile=\{case.profile} source=\{Repr(case.source)} diagnostics=\{Repr(result.diagnostics())}",
          )
          @exprcheck.verify_generated_snapshot(result, case.snapshot(collect~))
          mixed_clauses(result, case.clauses[:])
          assert_eq(result.source_phase, source_phase)
          assert_eq(result.deferred_imports, deferred_imports)
          assert_eq(result.import_assertions, import_assertions)
          assert_eq(result.source_type, Module)
          assert_eq(result.lang, JavaScript)
          assert_eq(result.tokens().is_empty(), !tokens)
          for node_index in 0..<result.tree.node_count() {
            let id = @ast.NodeId::from_index(node_index).unwrap()
            if result.tree.data(id)
              is ExportAllDeclaration(Present(exported), _, _) &&
              exported.raw() == 0U {
              present_zero += 1
            }
          }
          for token in result.tokens() {
            assert_true(source.slice(token.span) is Some(_))
          }
          exact += 1
          if !tokens {
            for compact in [false, true] {
              let bytes = @codegen.print(
                result.tree,
                compact~,
                comments=result.comments(),
              )
              let again = @parser.parse(
                source.revise(bytes).unwrap(),
                lang=JavaScript,
                source_type=Module,
                source_phase~,
                deferred_imports~,
                import_assertions~,
                preserve_parens~,
                comments=if collect { Collect } else { Skip },
              )
              @exprcheck.verify_round_trip(result, again)
              assert_eq(
                @codegen.print(again.tree, compact~, comments=again.comments()),
                bytes,
              )
              trips += 1
            }
          }
          for source_type in [@parser.SourceType::Script, CommonJs] {
            let negative = @parser.parse(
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
            negative.tree.validate()
            assert_true(negative.has_errors())
            assert_eq(negative.source_type, source_type)
            assert_eq(negative.tree.source_type(), source_type)
            assert_eq(negative.source_phase, source_phase)
            assert_eq(negative.deferred_imports, deferred_imports)
            assert_eq(negative.import_assertions, import_assertions)
            assert_false(negative.diagnostics().any(d => d.code == InvalidAst))
            for diagnostic in negative.diagnostics() {
              assert_true(source.slice(diagnostic.span) is Some(_))
            }
            negative_goals += 1
          }
        }
      }
    }
  }
  assert_eq(covered.length(), 1890)
  assert_eq(distinct.length(), 1890)
  assert_eq(exact, 15120)
  assert_eq(trips, 15120)
  assert_eq(negative_goals, 30240)
  assert_true(present_zero > 0)
  println(
    "mixed-module-model combinations=1890 distinct=\{distinct.length()} import-families=9 export-families=14 profiles=3 exact-checks=\{exact} semantic-round-trips=\{trips} negative-goal-policies=\{negative_goals}",
  )
  println("mixed-module-slots present-node-zero-checks=\{present_zero}")
}

///|
fn mixed_nodes(
  value : Json,
  kind : String,
  output : Array[Map[String, Json]],
) -> Unit {
  match value {
    Object(fields) => {
      if fields.get("type") == Some(@json.to_json(kind)) {
        output.push(fields)
      }
      for _, child in fields {
        mixed_nodes(child, kind, output)
      }
    }
    Array(values) =>
      for child in values {
        mixed_nodes(child, kind, output)
      }
    _ => ()
  }
}

///|
test "mixed oracle independently rejects phase source order raw span syntax and role mutations" {
  let cases = @modulemodel.generate_mixed(5205UL)
  let mut rejected = 0
  for
    (index, mutation) in [
      (1, "phase"),
      (0, "source"),
      (0, "order"),
      (0, "span"),
      (6, "options"),
    ] {
    let case = cases[index]
    let result = @parser.parse(
      @source.SourceText(
        case.source,
        file_id=@source.FileId::from_index(0).unwrap(),
      ),
      lang=JavaScript,
      source_type=Module,
      source_phase=YukuV1,
      deferred_imports=Tc39V1,
      import_assertions=Legacy2021,
    )
    @exprcheck.verify_generated_snapshot(result, case.expected)
    let changed = @json.parse(case.expected.stringify())
    let nodes : Array[Map[String, Json]] = []
    if mutation == "phase" {
      mixed_nodes(changed, "ImportDeclaration", nodes)
      for node in nodes {
        if node["phase"] == @json.to_json("source") {
          node["phase"] = @json.to_json("defer")
        }
      }
    } else if mutation == "source" {
      mixed_nodes(changed, "ExportNamedDeclaration", nodes)
      nodes[0]["source"] = @json.null
    } else if mutation == "options" {
      mixed_nodes(changed, "ImportExpression", nodes)
      for node in nodes {
        node["options"] = @json.null
      }
    } else {
      guard changed is { "program": { "body": Array(body), .. }, .. } else {
        fail("mixed body absent")
      }
      if mutation == "order" {
        let first = body[0]
        body[0] = body[1]
        body[1] = first
      } else {
        guard body[1] is Object(node) else { fail("mixed child absent") }
        node["start"] = @json.to_json(1)
      }
    }
    try @exprcheck.verify_generated_snapshot(result, changed) catch {
      _ => rejected += 1
    } noraise {
      _ => fail("mixed expected mutation accepted: " + mutation)
    }
    @exprcheck.verify_generated_snapshot(result, case.expected)
  }
  let case = cases[0]
  let result = @parser.parse(
    @source.SourceText(
      case.source,
      file_id=@source.FileId::from_index(0).unwrap(),
    ),
    lang=JavaScript,
    source_type=Module,
  )
  let changed = @json.parse(case.expected.stringify())
  let nodes : Array[Map[String, Json]] = []
  mixed_nodes(changed, "ExportNamedDeclaration", nodes)
  nodes[0]["source"] = @json.null // Changes remote ExportSpecifier.local from Name to Reference.
  try @exprcheck.verify_generated_roles(result, changed) catch {
    _ => rejected += 1
  } noraise {
    _ => fail("mixed role-only expectation mutation accepted")
  }
  @exprcheck.verify_generated_roles(result, case.expected)
  let clause_case = cases[6]
  let clause_result = @parser.parse(
    @source.SourceText(
      clause_case.source,
      file_id=@source.FileId::from_index(0).unwrap(),
    ),
    lang=JavaScript,
    source_type=Module,
  )
  let clauses = clause_case.clauses.copy()
  for index, value in clauses {
    if value == "with" {
      clauses[index] = "assert"
      break
    }
  }
  try mixed_clauses(clause_result, clauses[:]) catch {
    _ => rejected += 1
  } noraise {
    _ => fail("mixed attribute syntax mutation accepted")
  }
  mixed_clauses(clause_result, clause_case.clauses[:])
  assert_eq(rejected, 7)
  println(
    "mixed-oracle expected-mutations=7 rejections=7 correct-originals-restored=7",
  )
}
