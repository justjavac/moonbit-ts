///|
test "missing members preserve caller colon and postfix infix tokens" {
  let cases : Array[(Bytes, Int32, @ast.NodeKind)] = [
    (b"a?b.:c;", 4, ConditionalExpression),
    (b"a.+b;", 2, BinaryExpression),
    (b"a.();", 2, CallExpression),
    (b"a.[b];", 2, MemberExpression),
    (b"a..b;", 2, MemberExpression),
    (b"new a.();", 6, NewExpression),
  ]
  for (bytes, position, expected_kind) in cases {
    for tokens in [false, true] {
      for preserve_parens in [false, true] {
        let result = @parser.parse(
          input(bytes),
          lang=JavaScript,
          tokens~,
          preserve_parens~,
        )
        assert_eq(
          result.diagnostics().length(),
          1,
          msg="unexpected recovery cascade",
        )
        assert_eq(result.diagnostics()[0].code, ExpectedToken)
        assert_eq(result.diagnostics()[0].span, {
          start: position,
          end: position + 1,
        })
        assert_eq(result.diagnostics()[0].parameters().length(), 1)
        assert_eq(
          result.diagnostics()[0].parameters()[0],
          @diagnostics.Parameter::Text("a property name"),
        )
        assert_eq(result.tree.kind(primary(result)), expected_kind)
        let mut errors = 0
        for index in 0..<result.tree.node_count() {
          let id = @ast.NodeId::from_index(index).unwrap()
          if result.tree.kind(id) == ErrorNode {
            errors += 1
            assert_eq(result.tree.span(id), { start: position, end: position, })
            assert_eq(result.tree.flags(id), @ast.RECOVERED)
          }
        }
        assert_eq(errors, 1)
        result.tree.validate()
      }
    }
  }
}

///|
test "invalid node budgets report the node limit before scanning source" {
  for max_nodes in [0, -1] {
    let result = @parser.parse(
      input(b"a;"),
      lang=JavaScript,
      max_nodes~,
      tokens=true,
    )
    assert_eq(result.diagnostics().length(), 1)
    assert_eq(result.diagnostics()[0].code, NodeBudgetExceeded)
    assert_eq(result.diagnostics()[0].span, { start: 0, end: 0, })
    assert_eq(result.tree.node_count(), 1)
    assert_eq(result.tokens().length(), 0)
    result.tree.validate()
  }
}
