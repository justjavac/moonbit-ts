///|
fn verify_clause_syntax(
  result : @parser.ParseResult,
  expected : String,
) -> Unit raise {
  let tree = result.tree
  let statement = tree.child_at(tree.root(), 0)
  let attributes : @ast.ImportAttributes = match tree.data(statement) {
    ImportDeclaration(_, _, attributes)
    | ExportNamedDeclaration(_, _, _, attributes)
    | ExportAllDeclaration(_, _, attributes) => attributes
    _ => Absent
  }
  let syntax = match attributes {
    Absent => "absent"
    Present(_) => "with"
    LegacyAssert(_) => "assert"
  }
  assert_eq(syntax, expected)
}

///|
test "independent module model verifies phases clauses Unicode spans frames NoIn and semantic round trips" {
  let cases = @modulemodel.generate()
  assert_eq(cases.length(), 4000)
  let distinct : Map[String, Unit] = Map([])
  let mut exact = 0
  let mut trips = 0
  let mut strict_accepts = 0
  let mut strict_rejections = 0
  for index, case in cases {
    distinct[@utf8.decode(case.source)] = ()
    let source = @source.SourceText(
      case.source,
      file_id=@source.FileId::from_index(index).unwrap(),
    )
    for source_type in [@parser.SourceType::Module, Script, CommonJs] {
      if case.module_only && source_type != Module {
        continue
      }
      let expected = case.for_goal(is_module=source_type == Module)
      for preserve_parens in [false, true] {
        for tokens in [false, true] {
          let result = @parser.parse(
            source,
            lang=JavaScript,
            source_type~,
            source_phase=YukuV1,
            deferred_imports=Tc39V1,
            import_assertions=Legacy2021,
            preserve_parens~,
            tokens~,
            comments=Skip,
          )
          errdefer println(
            "independent module case=\{index} family=\{case.family} goal=\{Repr(source_type)} source=\{Repr(case.source)}",
          )
          @exprcheck.verify_generated_snapshot(result, expected)
          verify_clause_syntax(result, case.attribute_syntax)
          exact += 1
          if !tokens {
            for compact in [false, true] {
              let output = @codegen.print(result.tree, compact~)
              let again = @parser.parse(
                result.source().revise(output).unwrap(),
                lang=JavaScript,
                source_type~,
                source_phase=YukuV1,
                deferred_imports=Tc39V1,
                import_assertions=Legacy2021,
                preserve_parens~,
                comments=Skip,
              )
              @exprcheck.verify_round_trip(result, again)
              assert_eq(@codegen.print(again.tree, compact~), output)
              trips += 1
            }
          }
        }
      }
    }
    let strict = @parser.parse(
      source,
      lang=JavaScript,
      source_phase=Tc39V1,
      deferred_imports=Tc39V1,
      import_assertions=Legacy2021,
      comments=Skip,
    )
    assert_eq(
      !strict.has_errors(),
      case.supported_tc39,
      msg="strict source profile case=\{index} source=\{Repr(case.source)} diagnostics=\{Repr(strict.diagnostics())}",
    )
    strict.tree.validate()
    assert_false(strict.diagnostics().any(d => d.code == InvalidAst))
    if case.supported_tc39 {
      strict_accepts += 1
    } else {
      strict_rejections += 1
    }
  }
  assert_eq(exact, 30000)
  assert_eq(trips, 30000)
  assert_eq(strict_accepts + strict_rejections, 4000)
  println(
    "independent-module-model families=16 combinations=4000 distinct=\{distinct.length()} exact-checks=\{exact} semantic-round-trips=\{trips} strict-accepts=\{strict_accepts} strict-rejections=\{strict_rejections}",
  )
}

///|
test "independent module oracle rejects mutated phase options span and clause syntax expectations" {
  let cases = @modulemodel.generate()
  let mut rejected = 0
  for
    (index, mutation) in [
      (250, "phase"),
      (1750, "phase"),
      (1754, "options"),
      (250, "span"),
    ] {
    let case = cases[index]
    let result = @parser.parse(
      @source.SourceText(
        case.source,
        file_id=@source.FileId::from_index(index).unwrap(),
      ),
      lang=JavaScript,
      source_phase=YukuV1,
      deferred_imports=Tc39V1,
      import_assertions=Legacy2021,
    )
    @exprcheck.verify_generated_snapshot(result, case.expected)
    let expected = @json.parse(case.expected.stringify())
    guard expected is { "program": { "body": Array([Object(node)]), .. }, .. } else {
      fail("model root node absent")
    }
    if mutation == "span" {
      node["start"] = @json.to_json(1)
    } else {
      let target = if case.family <= 5 {
        node
      } else {
        guard node.get("expression") is Some(Object(expression)) else {
          fail("model expression absent")
        }
        expression
      }
      target[mutation] = if mutation == "phase" {
        @json.to_json("defer")
      } else {
        @json.null
      }
    }
    try @exprcheck.verify_generated_snapshot(result, expected) catch {
      _ => rejected += 1
    } noraise {
      _ => fail("mutated module expectation accepted")
    }
    @exprcheck.verify_generated_snapshot(result, case.expected)
  }
  let case = cases[256]
  let result = @parser.parse(
    @source.SourceText(
      case.source,
      file_id=@source.FileId::from_index(0).unwrap(),
    ),
    lang=JavaScript,
    source_phase=YukuV1,
    deferred_imports=Tc39V1,
    import_assertions=Legacy2021,
  )
  verify_clause_syntax(result, "assert")
  try verify_clause_syntax(result, "with") catch {
    _ => rejected += 1
  } noraise {
    _ => fail("legacy syntax mutation accepted")
  }
  assert_eq(rejected, 5)
  println(
    "module-oracle expected-mutations=5 rejections=5 originals-restored=4",
  )
}
