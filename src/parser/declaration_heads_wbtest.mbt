///|
test "declaration for-head hook leaves In Of and semicolons to the loop owner" {
  let cases : Array[(Bytes, @lexer.TokenKind, Int32)] = [
    (b"var x=a in b;", KwIn, 1),
    (b"var x=(a in b) in c;", KwIn, 1),
    (b"let x=a?b in c:d in e;", KwIn, 1),
    (b"const x of values;", KwOf, 1),
    (b"const x;rest", Semicolon, 1),
    (b"var x,y=0;rest", Semicolon, 2),
    (b"var x=f(a in b,[c in d]);rest", Semicolon, 1),
    (b"var x=a=b in c;", KwIn, 1),
  ]
  for (bytes, terminator, count) in cases {
    let context = statement_context(bytes)
    let scratch = context.scratch[:].to_owned()
    let quasis = context.quasi_scratch[:].to_owned()
    let header = context.variables(for_head=true)
    assert_eq(context.current.kind, terminator)
    assert_true(context.diagnostics.is_empty())
    assert_eq(context.scratch, scratch)
    assert_eq(context.quasi_scratch, quasis)
    assert_eq(context.depth, 0)
    assert_true(header.end <= context.current.span.start)
    let root = context.builder.program(
      context.builder.statement_list([header.id]),
      { start: 0, end: bytes.length(), },
    )
    let tree = context.builder.finish(root)
    guard tree.data(header.id) is VariableStatement(_, declarations) else {
      fail("expected declaration head")
    }
    assert_eq(declarations.length(), count)
    tree.validate()
  }
}

///|
test "NoIn declaration initialization changes only the outer expression permission" {
  let bytes = b"var x=a?b in c:d in e;"
  for for_head in [false, true] {
    let context = statement_context(bytes)
    let declaration = context.variables(for_head~)
    let root = context.builder.program(
      context.builder.statement_list([declaration.id]),
      { start: 0, end: bytes.length(), },
    )
    let tree = context.builder.finish(root)
    guard tree.data(declaration.id) is VariableStatement(Var, declarations) else {
      fail("expected variable declaration")
    }
    guard tree.data(tree.list_at(declarations, 0))
      is VariableDeclarator(_, Some(initializer)) else {
      fail("expected initializer")
    }
    guard tree.data(initializer)
      is ConditionalExpression(_, consequent, alternate) else {
      fail("expected conditional")
    }
    assert_true(tree.data(consequent) is BinaryExpression(_, _, In))
    assert_eq(
      tree.kind(alternate),
      if for_head {
        Identifier
      } else {
        BinaryExpression
      },
    )
    assert_eq(context.current.kind, if for_head { KwIn } else { Eof })
    assert_true(context.diagnostics.is_empty())
    tree.validate()
  }
}

///|
test "sloppy let expression bodies bypass declaration restrictions and lookahead remains bounded" {
  for bytes in [b"let;", b"let=0;", b"let in obj;", b"l\\u0065t;"] {
    let context = statement_context(bytes, source_type=Script)
    ignore(context.statement(declarations=false))
    assert_true(context.diagnostics.is_empty())
    assert_eq(context.current.kind, Eof)
  }
  let context = statement_context(b"let/*\n*/x=0;", source_type=Script)
  let before = context.current
  assert_false(context.let_is_identifier())
  assert_false(context.let_is_identifier())
  assert_eq(context.current, before)
  assert_eq(context.steps, 2)
  ignore(context.statement())
  assert_true(context.diagnostics.is_empty())
  assert_eq(context.current.kind, Eof)
  assert_eq(context.scanner.comments().length(), 1)
}

///|
test "a missing declaration-head binding leaves in available for recovery" {
  let context = statement_context(b"var in object;")
  ignore(context.variables(for_head=true))
  assert_eq(context.current.kind, KwIn)
  assert_eq(context.diagnostics.length(), 1)
  assert_eq(context.diagnostics[0].code, InvalidBindingIdentifier)
  assert_eq(context.scratch.length(), 1)
  assert_eq(context.quasi_scratch.length(), 1)
}
