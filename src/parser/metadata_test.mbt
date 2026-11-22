///|
test "assignment metadata is enabled while TypeScript grammar remains staged" {
  for bytes in [b"a += b;", b"a **= b;", b"a ||= b;"] {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_false(result.has_errors())
    assert_false(
      result.diagnostics().any(diagnostic => diagnostic.code == InvalidAst),
    )
    result.tree.validate()
  }
  for bytes in [b"a as b;", b"a satisfies b;"] {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_true(result.has_errors())
    assert_false(result.diagnostics().any(item => item.code == InvalidAst))
    result.tree.validate()
  }
  let result = @parser.parse(
    input(b"function f(a){let x=a;return x;}"),
    lang=JavaScript,
  )
  assert_false(result.has_errors())
  let tree = result.tree
  for index in 0..<tree.node_count() {
    let id = @ast.NodeId::from_index(index).unwrap()
    if tree.kind(id) == Identifier {
      let raw = tree.raw_text(id)
      if raw == b"f" {
        assert_eq(tree.identifier_role(id), Binding)
      }
    }
  }
}
