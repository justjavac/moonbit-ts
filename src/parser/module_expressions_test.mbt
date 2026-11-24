///|
test "module phases preserve ordinary source defer bindings and independent version switches" {
  let cases : Array[(String, @ast.ImportPhase, Bool, Bool, Bool)] = [
    ("import source from 'm';", Evaluate, false, false, false),
    ("import defer from 'm';", Evaluate, false, false, false),
    ("import source from from 'm';", Source, true, false, false),
    ("import source source from 'm';", Source, true, false, false),
    ("import source /*phase*/ local from 'm';", Source, true, false, false),
    ("import defer\n* as ns from 'm' with {};", Defer, false, true, false),
    ("import main from 'm' assert {};", Evaluate, false, false, true),
    (
      "import defer * as ns from 'm' assert {type:'json'};",
      Defer,
      false,
      true,
      true,
    ),
  ]
  let mut checks = 0
  for (text, phase, needs_source, needs_defer, needs_assert) in cases {
    for source_phase in [@parser.SourcePhaseImports::Disabled, Tc39V1, YukuV1] {
      for deferred_imports in [@parser.DeferredImports::Disabled, Tc39V1] {
        for
          import_assertions in [@parser.ImportAssertions::Disabled, Legacy2021] {
          for source_type in [@parser.SourceType::Module, Script, CommonJs] {
            for tokens in [false, true] {
              let result = @parser.parse(
                input(@utf8.encode(text)),
                lang=JavaScript,
                source_type~,
                source_phase~,
                deferred_imports~,
                import_assertions~,
                tokens~,
              )
              errdefer println(
                "phase config \{text} \{Repr(source_type)} \{Repr(source_phase)} \{Repr(deferred_imports)} \{Repr(import_assertions)}",
              )
              result.tree.validate()
              assert_eq(result.source_phase, source_phase)
              assert_eq(result.deferred_imports, deferred_imports)
              assert_eq(result.import_assertions, import_assertions)
              let accepted = source_type == Module &&
                (!needs_source || source_phase != Disabled) &&
                (!needs_defer || deferred_imports != Disabled) &&
                (!needs_assert || import_assertions != Disabled)
              assert_eq(
                !result.has_errors(),
                accepted,
                msg="\{Repr(result.diagnostics())}",
              )
              guard result.tree.data(result.tree.root()) is Program(body, _, _) else {
                fail("missing module root")
              }
              let declaration = result.tree.list_at(body, 0)
              assert_eq(result.tree.import_phase(declaration), phase)
              guard result.tree.data(declaration)
                is ImportDeclaration(specifiers, source, attributes) else {
                fail("missing declaration")
              }
              assert_eq(specifiers.length(), 1)
              assert_eq(result.tree.child_at(declaration, 1), source)
              assert_eq(attributes is LegacyAssert(_), needs_assert)
              assert_eq(
                result.tree.kind(result.tree.list_at(specifiers, 0)),
                if phase == Defer {
                  ImportNamespaceSpecifier
                } else {
                  ImportDefaultSpecifier
                },
              )
              if !result.has_errors() {
                assert_eq(result.tree.flags(declaration), 0U)
              }
              checks += 1
            }
          }
        }
      }
    }
  }
  assert_eq(checks, 576)
  println(
    "module-static-config sources=8 policies=576 exact-phase-and-clause-checks=576",
  )
}

///|
test "dynamic evaluate source and defer use their exact argument grammar in every source goal" {
  let cases : Array[(String, @ast.ImportPhase, Bool)] = [
    ("import('m');", Evaluate, false),
    ("import('m',);", Evaluate, false),
    ("import('m', 0);", Evaluate, false),
    ("import(a in b,{with:{type:42,type:true}},);", Evaluate, false),
    ("import((a,b),opts);", Evaluate, false),
    ("import.source('m');", Source, false),
    ("import /*a*/ . /*b*/ source /*c*/ (a in b);", Source, false),
    ("import.source((a,b)).then(handler);", Source, false),
    ("import.source('m',);", Source, true),
    ("import.source('m',{with:{type:'json'}},);", Source, true),
    ("import.defer('m');", Defer, false),
    ("import.defer('m',);", Defer, false),
    ("import.defer('m',{with:{type:42,type:true}})?.value;", Defer, false),
    ("import.defer((a,b),opts,);", Defer, false),
  ]
  let mut checks = 0
  for (text, phase, yuku_only) in cases {
    for source_phase in [@parser.SourcePhaseImports::Tc39V1, YukuV1] {
      for source_type in [@parser.SourceType::Module, Script, CommonJs] {
        for tokens in [false, true] {
          for preserve_parens in [false, true] {
            for collect_comments in [false, true] {
              let result = @parser.parse(
                input(@utf8.encode(text)),
                lang=JavaScript,
                source_type~,
                source_phase~,
                deferred_imports=Tc39V1,
                tokens~,
                preserve_parens~,
                comments=if collect_comments { Collect } else { Skip },
              )
              errdefer println(
                "dynamic import \{text} \{Repr(source_phase)} \{Repr(source_type)}",
              )
              result.tree.validate()
              assert_eq(
                !result.has_errors(),
                !yuku_only || source_phase == YukuV1,
                msg="\{Repr(result.diagnostics())}",
              )
              let mut imports = 0
              for index in 0..<result.tree.node_count() {
                let id = @ast.NodeId::from_index(index).unwrap()
                if result.tree.kind(id) == ImportExpression {
                  assert_eq(result.tree.import_phase(id), phase)
                  assert_true(result.tree.child_count(id) is (1 | 2))
                  imports += 1
                }
              }
              assert_eq(imports, 1)
              checks += 1
            }
          }
        }
      }
    }
  }
  assert_eq(checks, 672)
  println(
    "module-dynamic sources=14 policies=672 phase-edges=672 source-profile-difference=96",
  )
}

///|
test "module extension grammar rejects unsupported phases malformed clauses and invalid import calls" {
  let cases : Array[(Bytes, @diagnostics.Code)] = [
    (b"import.source('m');", UnsupportedModuleExtension),
    (b"import.defer('m');", UnsupportedModuleExtension),
    (b"import source local from 'm';", UnsupportedModuleExtension),
    (b"import defer * as ns from 'm';", UnsupportedModuleExtension),
    (b"import 'm' assert {};", UnsupportedModuleExtension),
  ]
  for (bytes, code) in cases {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    result.tree.validate()
    assert_true(result.diagnostics().any(d => d.code == code))
  }
  let invalid : Array[(Bytes, @diagnostics.Code)] = [
    (b"import.source();", InvalidImportCall),
    (b"import.source('m',opts);", InvalidImportCall),
    (b"import.source('m',);", InvalidImportCall),
    (b"import.defer();", InvalidImportCall),
    (b"import.defer(a,b,c);", InvalidImportCall),
    (b"import.defer(...args);", InvalidImportCall),
    (b"import.source(...args);", InvalidImportCall),
    (b"import(a,b,c);", InvalidImportCall),
    (b"import.\\u0073ource('m');", InvalidImportCall),
    (b"import.d\\u0065fer('m');", InvalidImportCall),
    (b"im\\u0070ort.source('m');", InvalidImportCall),
    (b"import.other;", InvalidMetaProperty),
    (b"new import.source('m');", InvalidNewCallee),
    (b"new import.defer('m');", InvalidNewCallee),
    (b"import source local,{} from 'm';", InvalidSourceImportSpecifier),
    (b"import source local from 'm' with {};", InvalidSourceImportSpecifier),
    (b"import source local from 'm' assert {};", InvalidSourceImportSpecifier),
    (b"import defer local from 'm';", InvalidDeferredImportSpecifier),
    (b"import defer from from 'm';", InvalidDeferredImportSpecifier),
    (b"import defer {named} from 'm';", InvalidDeferredImportSpecifier),
    (b"import defer local,* as ns from 'm';", InvalidDeferredImportSpecifier),
    (
      b"import 'm' assert {type:'json','t\\u0079pe':'json'};",
      DuplicateImportAttribute,
    ),
    (b"import 'm' assert {type:42};", InvalidImportAttribute),
    (b"export {} assert {};", InvalidExportAttributes),
  ]
  for (bytes, code) in invalid {
    for tokens in [false, true] {
      for preserve_parens in [false, true] {
        let result = @parser.parse(
          input(bytes),
          lang=JavaScript,
          source_phase=Tc39V1,
          deferred_imports=Tc39V1,
          import_assertions=Legacy2021,
          tokens~,
          preserve_parens~,
        )
        errdefer println("invalid module extension \{Repr(bytes)}")
        result.tree.validate()
        assert_true(result.has_errors())
        assert_true(
          result.diagnostics().any(d => d.code == code),
          msg="\{Repr(result.diagnostics())}",
        )
        assert_false(result.diagnostics().any(d => d.code == InvalidAst))
      }
    }
  }
  println(
    "module-invalid disabled=5 malformed-sources=24 malformed-policies=96",
  )
}

///|
test "legacy assertions preserve clause syntax canonical values and line terminator responsibility" {
  let valid = [
    "import 'm' assert {};", "import value from 'm' assert\n{type:'json',};", "import * as ns from 'm' assert {'é':'x','é':'y','\\uD800':'z','':'empty'};",
    "import 'm'/*no newline*/assert {t\\u0079pe:'json','mode':'\\uD800'};", "export * from 'm' assert {};",
    "export * as ns from 'm' assert {type:'json'};", "export {'a-b' as named} from 'm' assert {type:'json'};",
    "import source local from 'm' with {};", "import source local from 'm' assert {};",
    "import 'm'\nassert.equal(1,1);", "export * from 'm'\nassert.equal(1,1);",
  ]
  for text in valid {
    let result = @parser.parse(
      input(@utf8.encode(text)),
      lang=JavaScript,
      source_phase=YukuV1,
      deferred_imports=Tc39V1,
      import_assertions=Legacy2021,
    )
    assert_false(
      result.has_errors(),
      msg="\{text}: \{Repr(result.diagnostics())}",
    )
    result.tree.validate()
  }
  for
    text in [
      "import value from 'm'\nassert {type:'json'};", "import value from 'm'/*\n*/assert {type:'json'};",
      "export * from 'm'\r\nassert {type:'json'};", "export {named} from 'm'\u{2028}assert {type:'json'};",
      "import 'm' assert {type:'json'} with {};", "import 'm' with {type:'json'} assert {};",
    ] {
    let result = @parser.parse(
      input(@utf8.encode(text)),
      lang=JavaScript,
      import_assertions=Legacy2021,
    )
    assert_true(result.has_errors(), msg=text)
    result.tree.validate()
  }
  println("module-assertions valid=11 invalid-boundaries=6")
}
