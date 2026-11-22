///|
test "exact node capacities work and undersized capacities fail with owning empty trees" {
  let cases : Array[Bytes] = [
    b"a;", b"a=b=c?d:e;", b"(a,b),(c,d);", b"f(a,b,c);", b"[a,,...b];", b"({x:a,[b]:c,...d});",
    b"tag`a${b,c?d:e}f`;", b"new C(a).x;",
  ]
  for bytes in cases {
    for preserve_parens in [false, true] {
      let source = input(bytes)
      let complete = @parser.parse(source, lang=JavaScript, preserve_parens~)
      assert_false(complete.has_errors())
      let nodes = complete.tree.node_count()
      let exact = @parser.parse(
        source,
        lang=JavaScript,
        preserve_parens~,
        max_nodes=nodes,
      )
      assert_false(exact.has_errors())
      assert_eq(mode_signature(exact.tree), mode_signature(complete.tree))
      let limited = @parser.parse(
        source,
        lang=JavaScript,
        preserve_parens~,
        max_nodes=nodes - 1,
      )
      assert_eq(limited.tree.node_count(), 1)
      assert_true(
        limited.diagnostics().any(item => item.code == NodeBudgetExceeded),
      )
      assert_false(limited.diagnostics().any(item => item.code == InvalidAst))
      assert_eq(limited.source().bytes(), bytes)
      limited.tree.validate()
      let work = @parser.parse(
        source,
        lang=JavaScript,
        preserve_parens~,
        max_work=source.length() + 1,
      )
      assert_eq(work.tree.node_count(), 1)
      assert_true(
        work.diagnostics().any(item => item.code == WorkBudgetExceeded),
      )
      assert_false(work.diagnostics().any(item => item.code == InvalidAst))
      work.tree.validate()
      assert_eq(mode_signature(complete.tree), mode_signature(exact.tree))
    }
  }
}

///|
test "every recursive expression family stops at the depth budget without invalid storage" {
  let forms = [
    ("(", ")"),
    ("[", "]"),
    ("({x:", "})"),
    ("tag`x${", "}`"),
    ("new ", ""),
    ("!", ""),
    ("a=", ""),
    ("a?b:", ""),
  ]
  for (head, tail) in forms {
    let text = StringBuilder()
    for _ in 0..<256 {
      text.write_string(head)
    }
    text.write_string("c")
    for _ in 0..<256 {
      text.write_string(tail)
    }
    text.write_string(";")
    let source = input(@utf8.encode(text.to_string()))
    for preserve_parens in [false, true] {
      let result = @parser.parse(
        source,
        lang=JavaScript,
        preserve_parens~,
        max_depth=16,
        max_nodes=10000,
        max_work=100000,
      )
      assert_eq(result.tree.node_count(), 1)
      assert_true(
        result.diagnostics().any(item => item.code == WorkBudgetExceeded),
      )
      assert_false(result.diagnostics().any(item => item.code == InvalidAst))
      for diagnostic in result.diagnostics() {
        assert_true(source.slice(diagnostic.span) is Some(_))
      }
      result.tree.validate()
    }
  }
}

///|
test "input work is charged before scanning and empty programs respect minimal budgets" {
  let source = input(b"/*unterminated \xff")
  let result = @parser.parse(
    source,
    lang=JavaScript,
    tokens=true,
    max_work=source.length(),
  )
  assert_eq(result.diagnostics().length(), 1)
  assert_eq(result.diagnostics()[0].code, WorkBudgetExceeded)
  assert_eq(result.tokens().length(), 0)
  assert_eq(result.comments().length(), 0)
  let empty = @parser.parse(
    input(b""),
    lang=JavaScript,
    max_nodes=1,
    max_work=1,
    max_depth=1,
  )
  assert_false(empty.has_errors())
  assert_eq(empty.tree.node_count(), 1)
  empty.tree.validate()
  for max_depth in [0, -1] {
    let limited = @parser.parse(input(b"a;"), lang=JavaScript, max_depth~)
    assert_eq(limited.diagnostics().length(), 1)
    assert_eq(limited.diagnostics()[0].code, WorkBudgetExceeded)
    limited.tree.validate()
  }
}
