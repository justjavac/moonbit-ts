///|
fn source(bytes : BytesView) -> @source.SourceText {
  @source.SourceText(bytes, file_id=@source.FileId::from_index(3).unwrap())
}

///|
fn expect_error(
  operation : () -> Unit raise @ast.AstError,
  expected : @ast.AstError,
) -> Unit raise {
  try operation() catch {
    error => assert_eq(error, expected)
  } noraise {
    _ => fail("expected an AST error")
  }
}

///|
test "initial schema IDs are unique and round trip" {
  let kinds : Array[@ast.NodeKind] = [
    Program,
    Identifier,
    NumericLiteral,
    StringLiteral,
    BinaryExpression,
    AssignmentExpression,
    ParenthesizedExpression,
    VariableDeclarator,
    VariableStatement,
    ExpressionStatement,
    Block,
    FunctionDeclaration,
    ReturnStatement,
    EmptyStatement,
    ErrorNode,
    CallExpression,
  ]
  for i, kind in kinds {
    assert_eq(kind.id(), (i + 1).reinterpret_as_uint())
    assert_eq(@ast.NodeKind::from_id(kind.id()), Some(kind))
  }
  assert_true(@ast.NodeKind::from_id(0U) is None)
  assert_true(
    @ast.NodeKind::from_id((@ast.NODE_KIND_COUNT + 1).reinterpret_as_uint())
    is None,
  )
  let operators : Array[@ast.Operator] = [
    Add,
    Subtract,
    Multiply,
    Divide,
    Assign,
  ]
  for operator in operators {
    assert_eq(@ast.Operator::from_id(operator.id()), Some(operator))
  }
  assert_true(@ast.Operator::from_id(0U) is None)
}

///|
test "all prototype node fields and source-order children are preserved" {
  let input = source(b"f a b 1 \"s\"")
  let builder = @ast.Builder(input, node_capacity=32, extras_capacity=64)
  let name = builder.identifier({ start: 0, end: 1, })
  let a = builder.identifier({ start: 2, end: 3, })
  let b = builder.identifier({ start: 4, end: 5, })
  let number = builder.number({ start: 6, end: 7, })
  let string = builder.string_literal({ start: 8, end: 11, })
  assert_eq(name.raw(), 0U)
  let plus = builder.binary(a, number, Add, { start: 2, end: 7, })
  let assignment = builder.assignment(b, plus, { start: 2, end: 7, })
  let parens = builder.parenthesized(plus, { start: 2, end: 7, })
  let declaration = builder.declarator(b, Some(number), { start: 4, end: 7, })
  let declarations = builder.list([declaration])
  let variables = builder.variables(Const, declarations, { start: 4, end: 7, })
  let expression = builder.expression_statement(assignment, {
    start: 2,
    end: 7,
  })
  let returned = builder.return_statement(Some(parens), { start: 2, end: 7, })
  let empty = builder.empty_statement({ start: 1, end: 2, })
  let error = builder.error_node({ start: 11, end: 11, })
  let body = builder.block(
    builder.list([variables, expression, returned, empty]),
    { start: 0, end: 11, },
  )
  let types = builder.list([a])
  let parameters = builder.list([b])
  let function = builder.function_declaration(
    Some(name),
    parameters,
    body,
    { start: 0, end: 11, },
    type_parameters=types,
    return_type=number,
    flags=@ast.ASYNC | @ast.GENERATOR,
  )
  let arguments = builder.list([a, string])
  let call = builder.call(name, arguments, { start: 0, end: 11, })
  let called = builder.expression_statement(call, { start: 0, end: 11, })
  let statements = builder.list([function, variables, called, empty, error])
  let root = builder.program(statements, { start: 0, end: 11, })
  let tree = builder.finish(root)
  tree.validate()
  assert_eq(tree.node_count(), 19)
  assert_eq(tree.extras_count(), 22)
  assert_eq(tree.data(plus), BinaryExpression(a, number, Add))
  assert_eq(tree.data(declaration), VariableDeclarator(b, Some(number)))
  assert_eq(
    tree.data(function),
    FunctionDeclaration(Some(name), types, parameters, Some(number), body),
  )
  assert_eq(tree.flags(function), @ast.ASYNC | @ast.GENERATOR)
  assert_eq(tree.flags(error), @ast.RECOVERED)
  assert_eq(tree.raw_text(string).to_owned(), b"\"s\"")
  let expected_children = [name, a, b, number, body]
  assert_eq(tree.child_count(function), expected_children.length())
  for i, child in expected_children {
    assert_eq(tree.child_at(function, i), child)
  }
  assert_eq(tree.child_at(call, 0), name)
  assert_eq(tree.child_at(call, 2), string)
  assert_eq(tree.list_at(statements, 0), function)
  for index in 0..<tree.node_count() {
    let id = @ast.NodeId::from_index(index).unwrap()
    let count = tree.child_count(id)
    expect_error(() => ignore(tree.child_at(id, -1)), InvalidRange)
    expect_error(() => ignore(tree.child_at(id, count)), InvalidRange)
  }
  expect_error(() => ignore(tree.raw_text(root)), InvalidPayload)
  assert_eq(tree.source().slice(tree.span(number)).unwrap().to_owned(), b"1")
  expect_error(
    () => ignore(builder.number({ start: 6, end: 7, })),
    FrozenBuilder,
  )
  expect_error(() => ignore(builder.finish(root)), FrozenBuilder)
  tree.validate()
  assert_eq(tree.reserved_payload_bytes(), 32UL * 24UL + 64UL * 4UL)
}

///|
test "empty program and missing children do not confuse legal node zero" {
  let input = source(b"x")
  let builder = @ast.Builder(input)
  let zero = builder.identifier({ start: 0, end: 1, })
  let with_zero = builder.return_statement(Some(zero), { start: 0, end: 1, })
  let missing = builder.return_statement(None, { start: 1, end: 1, })
  let root = builder.program(builder.list([with_zero, missing]), {
    start: 0,
    end: 1,
  })
  let tree = builder.finish(root)
  tree.validate()
  assert_eq(tree.child_at(with_zero, 0).raw(), 0U)
  assert_eq(tree.child_count(missing), 0)
  expect_error(() => ignore(tree.child_at(missing, 0)), InvalidRange)
  let empty_builder = @ast.Builder(source(b""))
  let empty_root = empty_builder.program(empty_builder.list([]), {
    start: 0,
    end: 0,
  })
  let empty_tree = empty_builder.finish(empty_root)
  empty_tree.validate()
  assert_eq(empty_tree.node_count(), 1)
  assert_eq(empty_tree.child_count(empty_root), 0)
}

///|
test "invalid fields, flags, roots and explicit budgets are rejected" {
  let input = source(b"x")
  let builder = @ast.Builder(input, max_nodes=2, max_extras=1)
  let id = builder.identifier({ start: 0, end: 1, })
  expect_error(() => ignore(builder.finish(id)), InvalidRoot)
  expect_error(
    () => ignore(builder.number({ start: 0, end: 2, })),
    InvalidSpan({ start: 0, end: 2, }),
  )
  expect_error(
    () => ignore(builder.identifier({ start: 0, end: 1, }, flags=0x10000U)),
    InvalidFlags(0x10000U),
  )
  let invalid = @ast.NodeId::from_index(77).unwrap()
  expect_error(() => ignore(builder.list([id, invalid])), CapacityLimit)
  expect_error(
    () => ignore(builder.declarator(invalid, None, { start: 0, end: 1, })),
    InvalidNode(invalid),
  )
  ignore(builder.list([id]))
  expect_error(() => ignore(builder.list([id])), CapacityLimit)
  let root = builder.program(@ast.IndexRange::checked(0, 1, 1).unwrap(), {
    start: 0,
    end: 1,
  })
  expect_error(
    () => ignore(builder.error_node({ start: 0, end: 0, })),
    CapacityLimit,
  )
  let tree = builder.finish(root)
  tree.validate()
  expect_error(() => ignore(tree.kind(invalid)), InvalidNode(invalid))
  expect_error(() => ignore(tree.span(invalid)), InvalidNode(invalid))
}

///|
test "tree retains source and resolves only its original file generation" {
  let input = source(b"x")
  let builder = @ast.Builder(input)
  let id = builder.identifier({ start: 0, end: 1, })
  let reference = @ast.NodeRef(input, id)
  let root = builder.program(builder.list([id]), { start: 0, end: 1, })
  let original = builder.finish(root)
  let revised = input.revise(b"y").unwrap()
  let next = @ast.Builder(revised)
  let next_id = next.identifier({ start: 0, end: 1, })
  let next_root = next.program(next.list([next_id]), { start: 0, end: 1, })
  let replacement = next.finish(next_root)
  assert_eq(original.resolve(reference), Some(id))
  assert_true(replacement.resolve(reference) is None)
  assert_eq(original.raw_text(id).to_owned(), b"x")
  assert_eq(replacement.raw_text(next_id).to_owned(), b"y")
}
