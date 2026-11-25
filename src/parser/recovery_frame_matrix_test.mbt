///|
test "diagnosed inner frames restore caller permissions and preserve complete following statements" {
  let cases : Array[(String, @diagnostics.Code, Int32)] = [
    (
      "function f(){'use strict';with(obj);}with(obj)debugger;let tail=1;",
      StrictWith,
      5,
    ),
    (
      "async function f(a=await value){}var await=1;let tail=1;",
      AwaitInParameters,
      5,
    ),
    (
      "function* f(a=yield value){}var yield=1;let tail=1;",
      YieldInParameters,
      5,
    ),
    ("class C{x=arguments;}arguments;let tail=1;", InvalidFieldArguments, 7),
    ("class C{static{return 1;}}return 2;let tail=1;", InvalidStaticReturn, 4),
    (
      "function f(){import {x} from 'm';}await result;let tail=1;",
      InvalidModuleContext,
      2,
    ),
    (
      "for(;;){continue missing;break;}label:for(;;){break label;}let tail=1;",
      InvalidJumpTarget,
      7,
    ),
  ]
  let mut checks = 0
  for (text, code, goals) in cases {
    let bytes = @utf8.encode("/*π😀*/" + text)
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      let bit = match source_type {
        Script => 1
        Module => 2
        CommonJs => 4
      }
      if (goals & bit) == 0 {
        continue
      }
      for preserve_parens in [false, true] {
        for comments in [@lexer.CommentPolicy::Skip, Collect] {
          for tokens in [false, true] {
            let result = @parser.parse(
              input(bytes),
              lang=JavaScript,
              source_type~,
              preserve_parens~,
              comments~,
              tokens~,
            )
            assert_true(result.has_errors(), msg=text)
            assert_eq(
              result.diagnostics().length(),
              1,
              msg=text + " \{Repr(result.diagnostics())}",
            )
            assert_eq(result.diagnostics()[0].code, code, msg=text)
            assert_true(
              result.source().slice(result.diagnostics()[0].span) is Some(_),
            )
            result.tree.validate()
            let root = result.tree.root()
            let last = result.tree.child_at(
              root,
              result.tree.child_count(root) - 1,
            )
            assert_eq(result.tree.kind(last), VariableStatement, msg=text)
            assert_eq(
              result.source().slice(result.tree.span(last)),
              Some(b"let tail=1;"[:]),
            )
            assert_eq(result.tree.flags(root), @ast.RECOVERED)
            checks += 1
          }
        }
      }
    }
  }
  assert_eq(checks, 112)
  println(
    "recovery-frame complete-sources=7 goal-policies=112 anchors=112 local-errors=112",
  )
}
