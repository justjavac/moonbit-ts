///|
test "malformed phased imports meta and assertions retain following declaration and debugger anchors" {
  let broken = [
    "import.source(", "import.source('m',", "import.source('m',opts", "import.source(...",
    "import.defer(", "import.defer('m',", "import.defer(...", "import(", "import(...",
    "import.", "new.", "import.unknown", "import.source", "import.defer", "import source local from",
    "import defer * as", "import defer * as ns from", "import 'm' assert {type:",
    "export * from 'm' assert {type:", "export {named} from 'm' assert {",
  ]
  let mut policies = 0
  let mut anchors = 0
  for prefix in broken {
    let text = prefix + "\n\nlet anchor=1;debugger;"
    for source_type in [@parser.SourceType::Module, Script, CommonJs] {
      for preserve_parens in [false, true] {
        for tokens in [false, true] {
          for collect in [false, true] {
            let result = @parser.parse(
              input(@utf8.encode(text)),
              lang=JavaScript,
              source_type~,
              source_phase=YukuV1,
              deferred_imports=Tc39V1,
              import_assertions=Legacy2021,
              preserve_parens~,
              tokens~,
              comments=if collect { Collect } else { Skip },
            )
            errdefer println(
              "module recovery \{text} goal=\{Repr(source_type)}",
            )
            assert_true(result.has_errors())
            result.tree.validate()
            assert_false(
              result.diagnostics().any(d => d.code == InvalidAst),
              msg="\{Repr(result.diagnostics())}",
            )
            let tree = result.tree
            guard tree.data(tree.root()) is Program(body, _, _) else {
              fail("recovery program absent")
            }
            let mut found = 0
            for index in 0..<body.length() {
              let id = tree.list_at(body, index)
              if tree.kind(id) == VariableStatement {
                assert_eq(
                  tree.span(id).start,
                  @utf8.encode(prefix + "\n\n").length(),
                )
                found += 1
              } else if tree.kind(id) == DebuggerStatement {
                found += 1
              }
            }
            assert_eq(found, 2, msg="\{text}: \{Repr(result.diagnostics())}")
            for diagnostic in result.diagnostics() {
              assert_true(result.source().slice(diagnostic.span) is Some(_))
            }
            policies += 1
            anchors += found
          }
        }
      }
    }
  }
  assert_eq(policies, 480)
  assert_eq(anchors, 960)
  println("module-recovery complete-sources=20 policies=480 exact-anchors=960")
}

///|
test "module expression work depth and node stops keep owning source goals profiles and valid spans" {
  let source = input(
    b"import source data from 'm';import.defer('n',{with:{type:'json'}});import 'm' assert {type:'json'};",
  )
  let mut stops = 0
  for source_type in [@parser.SourceType::Module, Script, CommonJs] {
    for
      (max_work, max_nodes, max_depth) in [
        (source.length() + 8, 512, 64),
        (source.length() + 32, 512, 64),
        (10000, 1, 64),
        (10000, 4, 64),
        (10000, 512, 1),
      ] {
      let result = @parser.parse(
        source,
        lang=JavaScript,
        source_type~,
        source_phase=YukuV1,
        deferred_imports=Tc39V1,
        import_assertions=Legacy2021,
        max_work~,
        max_nodes~,
        max_depth~,
        tokens=true,
      )
      assert_true(
        result
        .diagnostics()
        .any(d => d.code is (WorkBudgetExceeded | NodeBudgetExceeded)),
      )
      result.tree.validate()
      assert_eq(result.source_phase, YukuV1)
      assert_eq(result.deferred_imports, Tc39V1)
      assert_eq(result.import_assertions, Legacy2021)
      assert_eq(result.source().bytes(), source.bytes())
      assert_eq(result.tree.source_type(), source_type)
      for diagnostic in result.diagnostics() {
        assert_true(source.slice(diagnostic.span) is Some(_))
      }
      stops += 1
    }
  }
  assert_eq(stops, 15)
  println("module-budgets owning-stops=15")
}
