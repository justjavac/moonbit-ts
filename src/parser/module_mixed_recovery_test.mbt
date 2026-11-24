///|
test "mixed module recovery checks exact phase diagnostics and anchors after completed context islands" {
  let prefix = "/* λ */import data from 'm';export {data};function f(){return ()=>import.meta;}class C{field=import(new.target);static{import('ok');}}\n"
  let broken : Array[
    (String, @diagnostics.Code, Int32, Int32, @parser.SourcePhaseImports),
  ] = [
    ("import.source('m');", UnsupportedModuleExtension, 7, 13, Disabled),
    ("import.defer('m');", UnsupportedModuleExtension, 7, 12, Disabled),
    (
      "import source local from 'm';",
      UnsupportedModuleExtension,
      7,
      13,
      Disabled,
    ),
    (
      "import defer * as ns from 'm';",
      UnsupportedModuleExtension,
      7,
      12,
      Disabled,
    ),
    ("import 'm' assert {};", UnsupportedModuleExtension, 11, 17, Disabled),
    ("import.source('m',opts);", InvalidImportCall, 0, 23, Tc39V1),
    ("import.source('m',);", InvalidImportCall, 0, 19, Tc39V1),
    (
      "import source local,{} from 'm';",
      InvalidSourceImportSpecifier,
      7,
      13,
      YukuV1,
    ),
    (
      "import defer local from 'm';",
      InvalidDeferredImportSpecifier,
      7,
      12,
      YukuV1,
    ),
  ]
  let mut policies = 0
  let mut anchors = 0
  for (body, code, start, end, source_phase) in broken {
    let text = prefix + body + "\nlet anchor=1;import('tail');debugger;"
    let source = input(@utf8.encode(text))
    let offset = @utf8.encode(prefix).length()
    let anchor_start = @utf8.encode(prefix + body + "\n").length()
    for tokens in [false, true] {
      for collect in [false, true] {
        for preserve_parens in [false, true] {
          let result = @parser.parse(
            source,
            lang=JavaScript,
            source_type=Module,
            source_phase~,
            deferred_imports=if source_phase == Disabled {
              Disabled
            } else {
              Tc39V1
            },
            import_assertions=if source_phase == Disabled {
              Disabled
            } else {
              Legacy2021
            },
            tokens~,
            preserve_parens~,
            comments=if collect { Collect } else { Skip },
          )
          errdefer println(
            "mixed module recovery \{text}: \{Repr(result.diagnostics())}",
          )
          result.tree.validate()
          assert_eq(result.diagnostics().length(), 1)
          assert_eq(result.diagnostics()[0].code, code)
          assert_eq(result.diagnostics()[0].span, @source.Span::{
            start: offset + start,
            end: offset + end,
          })
          assert_true(result.diagnostics()[0].parameters().is_empty())
          guard result.tree.data(result.tree.root()) is Program(program, _, _) else {
            fail("mixed recovered Program absent")
          }
          let mut found = 0
          for index in 0..<program.length() {
            let id = result.tree.list_at(program, index)
            let span = result.tree.span(id)
            if span.start < anchor_start {
              continue
            }
            match result.tree.data(id) {
              VariableStatement(_, _) => {
                assert_eq(span.start, anchor_start)
                found += 1
              }
              ExpressionStatement(expression) => {
                assert_eq(result.tree.kind(expression), ImportExpression)
                assert_eq(result.tree.import_phase(expression), Evaluate)
                found += 1
              }
              DebuggerStatement => found += 1
              _ => fail("unexpected recovery statement after mixed anchor")
            }
          }
          assert_eq(found, 3)
          assert_eq(result.source().bytes(), source.bytes())
          assert_eq(result.source_type, Module)
          assert_eq(result.source_phase, source_phase)
          policies += 1
          anchors += found
        }
      }
    }
  }
  assert_eq(policies, 72)
  assert_eq(anchors, 216)
  println(
    "mixed-module-exact-recovery complete-sources=9 policies=72 diagnostic-byte-intervals=72 anchors=216",
  )
}

///|
test "mixed unterminated module grammar recovers after imports exports function class and static islands" {
  let prefix = "import data from 'm';export {data};function f(){return import.meta;}class C{field=import(new.target);}\n"
  let broken = [
    "import {", "export {", "import source local from", "import defer * as", "import.source(",
    "import.defer('m',", "export * from 'm' assert {type:", "import 'm' with {type:",
    "async function f(a=import(await x)){}", "function* g(a=import(yield x)){}",
    "class Broken{field=import(arguments);}", "class Broken{static{import(await x);}}",
    "function broken(){return import(super.value);}", "class Broken{field=import(super());}",
  ]
  let mut policies = 0
  let mut anchors = 0
  for body in broken {
    let text = prefix + body + "\n\nlet anchor=1;debugger;"
    let source = input(@utf8.encode(text))
    let boundary = @utf8.encode(prefix + body + "\n\n").length()
    for source_type in [@parser.SourceType::Module, Script, CommonJs] {
      for tokens in [false, true] {
        for collect in [false, true] {
          for preserve_parens in [false, true] {
            let result = @parser.parse(
              source,
              lang=JavaScript,
              source_type~,
              source_phase=YukuV1,
              deferred_imports=Tc39V1,
              import_assertions=Legacy2021,
              tokens~,
              preserve_parens~,
              comments=if collect { Collect } else { Skip },
            )
            errdefer println(
              "mixed recovery goal=\{Repr(source_type)} source=\{text}: \{Repr(result.diagnostics())}",
            )
            result.tree.validate()
            assert_true(result.has_errors())
            assert_false(result.diagnostics().any(d => d.code == InvalidAst))
            guard result.tree.data(result.tree.root()) is Program(program, _, _) else {
              fail("mixed recovery root absent")
            }
            let mut found = 0
            for index in 0..<program.length() {
              let node = result.tree.list_at(program, index)
              if result.tree.span(node).start < boundary {
                continue
              }
              match result.tree.data(node) {
                VariableStatement(_, _) => {
                  assert_eq(result.tree.span(node).start, boundary)
                  found += 1
                }
                DebuggerStatement => found += 1
                _ => fail("unexpected node after mixed recovery boundary")
              }
            }
            assert_eq(found, 2)
            for diagnostic in result.diagnostics() {
              assert_true(source.slice(diagnostic.span) is Some(_))
            }
            policies += 1
            anchors += found
          }
        }
      }
    }
  }
  assert_eq(policies, 336)
  assert_eq(anchors, 672)
  println(
    "mixed-module-island-recovery complete-sources=14 goals=3 policies=336 exact-anchors=672",
  )
}

///|
test "mixed module all language requests and budget stops retain owning metadata and old results" {
  let source = input(
    b"import data from 'm';export {data};function f(a=()=>import(new.target)){return import.meta;}class C{field=import.meta;static{import('m');}}",
  )
  let mut policies = 0
  let mut adoptions = 0
  let mut stops = 0
  for source_type in [@parser.SourceType::Module, Script, CommonJs] {
    for lang in [@parser.Lang::JavaScript, Jsx, TypeScript, Tsx] {
      for source_phase in [@parser.SourcePhaseImports::Disabled, Tc39V1, YukuV1] {
        for tokens in [false, true] {
          for preserve_parens in [false, true] {
            let result = @parser.parse(
              source,
              lang~,
              source_type~,
              source_phase~,
              deferred_imports=Tc39V1,
              import_assertions=Legacy2021,
              tokens~,
              preserve_parens~,
            )
            result.tree.validate()
            assert_eq(
              result.has_errors(),
              lang != JavaScript || source_type != Module,
            )
            if lang != JavaScript {
              assert_eq(result.diagnostics().length(), 1)
              assert_eq(result.diagnostics()[0].code, UnsupportedLanguage)
            }
            assert_eq(result.lang, lang)
            assert_eq(result.tree.lang(), lang)
            assert_eq(result.source_type, source_type)
            assert_eq(result.tree.source_type(), source_type)
            let adopted = @parser.ParseResult::from_tree(
              result.tree,
              source_phase~,
              deferred_imports=Tc39V1,
              import_assertions=Legacy2021,
              diagnostics=result.diagnostics(),
              comments=result.comments(),
              tokens=result.tokens(),
            )
            assert_eq(adopted.lang, lang)
            assert_eq(adopted.source_type, source_type)
            assert_eq(adopted.source_phase, source_phase)
            assert_eq(adopted.deferred_imports, Tc39V1)
            assert_eq(adopted.import_assertions, Legacy2021)
            assert_eq(adopted.source().bytes(), source.bytes())
            assert_eq(
              adopted.diagnostics().length(),
              result.diagnostics().length(),
            )
            for index, diagnostic in adopted.diagnostics() {
              let original = result.diagnostics()[index]
              assert_eq(diagnostic.code, original.code)
              assert_eq(diagnostic.span, original.span)
              assert_eq(diagnostic.severity, original.severity)
              assert_eq(
                diagnostic.parameters().length(),
                original.parameters().length(),
              )
              assert_true(diagnostic.parameters().is_empty())
            }
            assert_eq(adopted.tokens(), result.tokens())
            assert_eq(adopted.comments(), result.comments())
            let later = @parser.parse(
              input(b"import.source(...x);"),
              lang=JavaScript,
              source_phase=Tc39V1,
            )
            assert_true(later.has_errors())
            assert_eq(adopted.source().bytes(), source.bytes())
            assert_eq(result.source().bytes(), source.bytes())
            policies += 1
            adoptions += 1
          }
        }
      }
    }
    for source_phase in [@parser.SourcePhaseImports::Disabled, Tc39V1, YukuV1] {
      for
        (max_nodes, max_work, max_depth) in [
          (0, 100000, 64),
          (2, 100000, 64),
          (10000, 1, 64),
          (10000, source.length() + 8, 64),
          (10000, 100000, 0),
          (10000, 100000, 1),
        ] {
        let result = @parser.parse(
          source,
          lang=JavaScript,
          source_type~,
          source_phase~,
          deferred_imports=Tc39V1,
          import_assertions=Legacy2021,
          max_nodes~,
          max_work~,
          max_depth~,
          tokens=true,
        )
        result.tree.validate()
        assert_true(
          result
          .diagnostics()
          .any(d => d.code is (NodeBudgetExceeded | WorkBudgetExceeded)),
        )
        assert_eq(result.source_type, source_type)
        assert_eq(result.source_phase, source_phase)
        assert_eq(result.deferred_imports, Tc39V1)
        assert_eq(result.import_assertions, Legacy2021)
        assert_eq(result.source().bytes(), source.bytes())
        for diagnostic in result.diagnostics() {
          assert_true(source.slice(diagnostic.span) is Some(_))
        }
        stops += 1
      }
    }
  }
  assert_eq(policies, 144)
  assert_eq(adoptions, 144)
  assert_eq(stops, 54)
  println(
    "mixed-module-owning language-goal-policies=144 adoptions=144 old-results=144 budget-stops=54",
  )
}
