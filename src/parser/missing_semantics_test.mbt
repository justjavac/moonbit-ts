///|
test "missing semantic children retain zero-width recovery nodes and caller anchors" {
  let prefix = @utf8.encode("/*π😀*/")
  let cases : Array[(String, Int32, @ast.NodeKind, Bool)] = [
    ("let x=;let tail=1;", 6, ErrorNode, false),
    ("throw ;let tail=1;", 6, ErrorNode, false),
    ("a.;let tail=1;", 2, ErrorNode, false),
    ("if(ok)else debugger;let tail=1;", 6, ErrorNode, false),
    ("function f()let tail=1;", 12, Block, false),
    ("class C let tail=1;", 8, ClassBody, false),
    ("export default ;let tail=1;", 15, ErrorNode, true),
    ("import {x as } from 'm';let tail=1;", 13, ErrorNode, true),
  ]
  let mut checks = 0
  for (text, offset, kind, module_only) in cases {
    let bytes = prefix + @utf8.encode(text)
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      if module_only && source_type != Module {
        continue
      }
      for preserve_parens in [false, true] {
        for collect in [false, true] {
          let source = input(bytes)
          let result = @parser.parse(
            source,
            lang=JavaScript,
            source_type~,
            preserve_parens~,
            comments=if collect { @lexer.CommentPolicy::Collect } else { Skip },
            tokens=collect,
          )
          assert_true(result.has_errors(), msg=text)
          assert_false(
            result.diagnostics().any(issue => issue.code == InvalidAst),
            msg=text,
          )
          result.tree.validate()
          let mut matches = 0
          for index in 0..<result.tree.node_count() {
            let id = @ast.NodeId::from_index(index).unwrap()
            if result.tree.kind(id) == kind &&
              result.tree.span(id) ==
              {
                start: prefix.length() + offset,
                end: prefix.length() + offset,
              } &&
              (result.tree.flags(id) & @ast.RECOVERED) != 0U {
              matches += 1
            }
          }
          assert_eq(matches, 1, msg=text)
          let root = result.tree.root()
          let tail = result.tree.child_at(
            root,
            result.tree.child_count(root) - 1,
          )
          assert_eq(result.tree.kind(tail), VariableStatement, msg=text)
          assert_eq(
            result.source().slice(result.tree.span(tail)),
            Some(b"let tail=1;"[:]),
          )
          for issue in result.diagnostics() {
            assert_true(source.slice(issue.span) is Some(_))
          }
          let revision = source.revise(b"let next=2;").unwrap()
          assert_false(
            @parser.parse(revision, lang=JavaScript, source_type~).has_errors(),
          )
          assert_eq(result.source().bytes(), bytes[:])
          result.tree.validate()
          checks += 1
        }
      }
    }
  }
  assert_eq(checks, 80)
  println(
    "missing-semantic children=8 policies=80 anchors=80 old-owning-results=80",
  )
}

///|
test "legitimate empty lists holes bodies and nullable children are not missing errors" {
  for
    bytes in [
      b";", b"[];[,];", b"function f(){}", b"class C{}", b"function* f(){yield;}",
      b"try{}catch{}", b"import 'm';export {};",
    ] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Module,
    )
    assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
    result.tree.validate()
    for index in 0..<result.tree.node_count() {
      let id = @ast.NodeId::from_index(index).unwrap()
      assert_false(result.tree.kind(id) == ErrorNode)
      assert_eq(result.tree.flags(id) & @ast.RECOVERED, 0U)
    }
  }
}
