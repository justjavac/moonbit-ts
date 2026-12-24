///|
fn type_expression_initializer(
  tree : @ast.Tree,
  index : Int32,
) -> @ast.NodeId raise {
  let declaration = tree.child_at(tree.child_at(tree.root(), index), 0)
  guard tree.data(declaration) is VariableDeclarator(_, Some(initializer)) else {
    fail("missing variable initializer")
  }
  initializer
}

///|
test "TS invocation lists retain presence and put types before value arguments" {
  let source = input(
    b"const a = f<>(); const b = new Box<T>; const c = tag<A<B>>`q`; const d = base?.item!.method<T>(value); const e = f<T>;",
  )
  let parsed = @parser.parse(source, lang=TypeScript, tokens=true)
  let tree = parsed.tree
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  tree.validate()
  let call = type_expression_initializer(tree, 0)
  let construct = type_expression_initializer(tree, 1)
  let tag = type_expression_initializer(tree, 2)
  let chain = type_expression_initializer(tree, 3)
  let instantiation = type_expression_initializer(tree, 4)
  guard tree.data(call) is CallExpression(_, values, false) else {
    fail("expected empty explicit type list on call")
  }
  assert_eq(values.length(), 0)
  assert_eq(tree.expression_type_arguments(call).unwrap().length(), 0)
  assert_true(tree.data(construct) is NewExpression(_, _, false))
  assert_eq(tree.kind(tree.child_at(construct, 1)), TypeReference)
  assert_eq(tree.kind(tree.child_at(tag, 1)), TypeReference)
  assert_eq(tree.kind(tree.child_at(tag, 2)), TemplateLiteral)
  assert_true(tree.data(instantiation) is InstantiationExpression(_, _))
  guard tree.data(chain) is ChainExpression(call) else {
    fail("optional extent ended at non-null link")
  }
  let callee = tree.child_at(call, 0)
  assert_false((tree.flags(call) & @ast.OPTIONAL_CALL) != 0U)
  assert_true(tree.data(tree.child_at(callee, 0)) is NonNullExpression(_))
  assert_eq(tree.kind(tree.child_at(call, 1)), TypeReference)
  assert_eq(tree.raw_text(tree.child_at(call, 2)), b"value")
  assert_eq(tree.child_count(call), 3)
}

///|
test "TS rejected generic lookahead restores expression shift tokens and trivia" {
  let source = input(
    b"const a = f< /*one*/ T> + x; const b = a < t /*two*/ >> w; const c = x << z; const d = a < Box<T>> z;",
  )
  let js = @parser.parse(source, lang=JavaScript, tokens=true)
  let ts = @parser.parse(source, lang=TypeScript, tokens=true)
  assert_false(js.has_errors(), msg="\{Repr(js.diagnostics())}")
  assert_false(ts.has_errors(), msg="\{Repr(ts.diagnostics())}")
  js.tree.validate()
  ts.tree.validate()
  assert_eq(ts.tokens(), js.tokens())
  assert_eq(ts.comments(), js.comments())
  assert_eq(ts.tree.extras_count(), js.tree.extras_count())
  assert_eq(ts.tree.node_count(), js.tree.node_count())
  for i in 0..<4 {
    let id = type_expression_initializer(ts.tree, i)
    assert_eq(ts.tree.kind(id), BinaryExpression)
    assert_true(ts.tree.expression_type_arguments(id) is None)
  }
}

///|
test "TS assertion suffixes stop at line terminators and JS keeps comparisons" {
  let source = input(b"a\n!x; a\nas(x); a\nsatisfies(x);")
  let ts = @parser.parse(source, lang=TypeScript)
  assert_false(ts.has_errors(), msg="\{Repr(ts.diagnostics())}")
  assert_eq(ts.tree.child_count(ts.tree.root()), 6)
  let call = input(b"const x = f<T>(arg);")
  let js_call = @parser.parse(call, lang=JavaScript)
  let ts_call = @parser.parse(call, lang=TypeScript)
  assert_false(js_call.has_errors())
  assert_false(ts_call.has_errors())
  assert_eq(
    js_call.tree.kind(type_expression_initializer(js_call.tree, 0)),
    BinaryExpression,
  )
  assert_eq(
    ts_call.tree.kind(type_expression_initializer(ts_call.tree, 0)),
    CallExpression,
  )
}

///|
test "TS generic speculation charges the work of rejected nested type scans" {
  let text = StringBuilder()
  text.write_string("const x = f<")
  for _ in 0..<64 {
    text.write_string("Box<")
  }
  text.write_string("T")
  for _ in 0..<65 {
    text.write_string(">")
  }
  text.write_string(" value;")
  let source = input(@utf8.encode(text.to_string()))
  let parsed = @parser.parse(
    source,
    lang=TypeScript,
    max_work=source.length() + 150,
  )
  assert_true(parsed.diagnostics().any(item => item.code == WorkBudgetExceeded))
  assert_eq(parsed.tree.node_count(), 1)
  assert_eq(parsed.tree.flags(parsed.tree.root()), @ast.RECOVERED)
  parsed.tree.validate()
}

///|
test "TS grouped assertions preserve assignable operands and strict restrictions" {
  let valid = input(
    b"const a = (name as T as U) = value; const b = (<T>item) = value; const c = (slot satisfies T) = value;",
  )
  for preserve_parens in [false, true] {
    let parsed = @parser.parse(valid, lang=TypeScript, preserve_parens~)
    assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
    parsed.tree.validate()
    for i in 0..<3 {
      let initializer = type_expression_initializer(parsed.tree, i)
      assert_true(
        parsed.tree.data(initializer) is AssignmentExpression(_, _, Assign),
      )
    }
  }
  for
    invalid in [
      b"name as T = value;", b"(base?.item as T) = value;", b"(eval as T) = value;",
    ] {
    let parsed = @parser.parse(input(invalid), lang=TypeScript)
    assert_true(
      parsed.diagnostics().any(item => item.code == InvalidAssignmentTarget),
    )
    parsed.tree.validate()
  }
}
