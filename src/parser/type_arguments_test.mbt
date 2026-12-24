///|
test "nested TS type arguments split closers without changing expression shifts" {
  let source = input(
    @utf8.encode("// 😀\nlet x: pkg.Box<Outer<Inner<Ω>>>=value >> 1;"),
  )
  for tokens in [false, true] {
    let parsed = @parser.parse(source, lang=TypeScript, tokens~)
    assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
    let tree = parsed.tree
    tree.validate()
    let statement = tree.child_at(tree.root(), 0)
    let declaration = tree.child_at(statement, 0)
    guard tree.data(declaration)
      is TypedVariableDeclarator(_, root_type, Some(initializer)) else {
      fail("missing typed declaration")
    }
    guard tree.data(root_type) is TypeReference(_, outer_args) &&
      tree.data(tree.list_at(outer_args, 0)) is TypeReference(_, inner_args) &&
      tree.data(tree.list_at(inner_args, 0)) is TypeReference(_, leaf_args) else {
      fail("missing source-ordered nested arguments")
    }
    assert_eq(
      tree.source().slice(tree.span(root_type)).unwrap(),
      @utf8.encode("pkg.Box<Outer<Inner<Ω>>>"),
    )
    let leaf = tree.list_at(leaf_args, 0)
    assert_eq(tree.source().slice(tree.span(leaf)).unwrap(), @utf8.encode("Ω"))
    assert_true(tree.data(initializer) is BinaryExpression(_, _, ShiftRight))
    let closes = parsed
      .tokens()
      .iter()
      .filter(token => token.kind == GreaterThan)
      .to_array()
    assert_eq(closes.length(), if tokens { 3 } else { 0 })
    if tokens {
      let end = tree.span(root_type).end
      for i, token in closes {
        assert_eq(token.span, { start: end - 3 + i, end: end - 2 + i, })
      }
      assert_eq(
        parsed.tokens().iter().filter(token => token.kind == ShiftRight).count(),
        1,
      )
    }
  }
}

///|
test "a missing angle close preserves the following declaration" {
  let parsed = @parser.parse(
    input(b"let x: Box<Item;\nlet next: number;"),
    lang=TypeScript,
  )
  let tree = parsed.tree
  tree.validate()
  assert_eq(parsed.diagnostics().length(), 1)
  assert_eq(parsed.diagnostics()[0].span, { start: 15, end: 16, })
  assert_eq(tree.child_count(tree.root()), 2)
  let first = tree.child_at(tree.child_at(tree.root(), 0), 0)
  let annotation = tree.child_at(first, 1)
  assert_eq(tree.source().slice(tree.span(annotation)).unwrap(), b"Box<Item")
  assert_true((tree.flags(annotation) & @ast.RECOVERED) != 0U)
  let following = tree.child_at(tree.child_at(tree.root(), 1), 0)
  assert_eq(tree.raw_text(tree.child_at(following, 0)), b"next")
}
