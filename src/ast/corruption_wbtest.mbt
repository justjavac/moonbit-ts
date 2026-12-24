///|
fn expect_invalid_tree(tree : Tree, expected : AstError) -> Unit raise {
  try tree.validate() catch {
    actual => assert_eq(actual, expected)
  } noraise {
    _ => fail("corrupted AST was accepted")
  }
}

///|
test "validator rejects corrupted kinds flags source spans and root roles" {
  let input = @source.SourceText(
    b"x",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = Builder(input)
  let x = builder.identifier({ start: 0, end: 1, })
  let root = builder.program(builder.list([x]), { start: 0, end: 1, })
  let tree = builder.finish(root)
  let original = tree.hot[0]
  tree.hot[0] = {
    kind_flags: 0U,
    p0: original.p0,
    p1: original.p1,
    p2: original.p2,
  }
  expect_invalid_tree(tree, InvalidPayload)
  tree.hot[0] = {
    kind_flags: original.kind_flags | (4U << 16),
    p0: original.p0,
    p1: original.p1,
    p2: original.p2,
  }
  expect_invalid_tree(tree, InvalidFlags(4U))
  tree.hot[0] = original
  tree.spans[0] = { start: -1, end: 1, }
  expect_invalid_tree(tree, InvalidSpan({ start: -1, end: 1, }))
  tree.spans[0] = { start: 0, end: 1, }
  tree.hot[0] = { kind_flags: original.kind_flags, p0: 0U, p1: 2U, p2: 0U, }
  expect_invalid_tree(tree, InvalidSpan({ start: 0, end: 2, }))
  try tree.raw_text(x) catch {
    InvalidSpan(span) => assert_eq(span, { start: 0, end: 2, })
    _ => fail("unexpected raw text error")
  } noraise {
    _ => fail("out-of-source raw view was returned")
  }
  tree.hot[0] = original
  let root_record = tree.hot[root.raw().reinterpret_as_int()]
  tree.hot[root.raw().reinterpret_as_int()] = original
  expect_invalid_tree(tree, InvalidRoot)
  tree.hot[root.raw().reinterpret_as_int()] = root_record
  tree.validate()
}

///|
test "raw text rejects malformed literal metadata before reading its span" {
  let input = @source.SourceText(
    b"true",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = Builder(input)
  let span : @source.Span = { start: 0, end: 4, }
  let literal = builder.boolean_literal(true, span)
  let tree = builder.finish(builder.program(builder.list([literal]), span))
  let index = literal.raw().reinterpret_as_int()
  tree.hot[index] = { ..tree.hot[index], p0: 2U, }
  try tree.raw_text(literal) catch {
    error => assert_eq(error, InvalidPayload)
  } noraise {
    _ => fail("raw text accepted a malformed literal")
  }
}

///|
test "complex node payloads reject invalid enum words truncated extras and reserved fields" {
  let input = @source.SourceText(
    b"f x",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = Builder(input)
  let name = builder.identifier({ start: 0, end: 1, })
  let x = builder.identifier({ start: 2, end: 3, })
  let binary = builder.binary(x, x, Add, { start: 2, end: 3, })
  let decl = builder.declarator(x, None, { start: 2, end: 3, })
  let variables = builder.variables(Var, builder.list([decl]), {
    start: 2,
    end: 3,
  })
  let body = builder.block(builder.list([]), { start: 0, end: 3, })
  let function = builder.function_declaration(
    Some(name),
    builder.list([]),
    body,
    { start: 0, end: 3, },
  )
  let root = builder.program(builder.list([binary, variables, function]), {
    start: 0,
    end: 3,
  })
  let tree = builder.finish(root)
  let binary_index = binary.raw().reinterpret_as_int()
  let binary_record = tree.hot[binary_index]
  for invalid_operator in [0U, Operator::Assign.id()] {
    tree.hot[binary_index] = {
      kind_flags: binary_record.kind_flags,
      p0: binary_record.p0,
      p1: binary_record.p1,
      p2: invalid_operator,
    }
    expect_invalid_tree(tree, InvalidPayload)
  }
  tree.hot[binary_index] = binary_record
  let variable_index = variables.raw().reinterpret_as_int()
  let variable_record = tree.hot[variable_index]
  tree.hot[variable_index] = {
    kind_flags: variable_record.kind_flags,
    p0: variable_record.p0,
    p1: variable_record.p1,
    p2: 0U,
  }
  expect_invalid_tree(tree, InvalidPayload)
  tree.hot[variable_index] = variable_record
  let function_index = function.raw().reinterpret_as_int()
  let function_record = tree.hot[function_index]
  tree.hot[function_index] = {
    kind_flags: function_record.kind_flags,
    p0: 0xffffffffU,
    p1: function_record.p1,
    p2: function_record.p2,
  }
  expect_invalid_tree(tree, InvalidPayload)
  tree.hot[function_index] = function_record
  let reserved_index = function_record.p0.reinterpret_as_int() + 7
  tree.extras[reserved_index] = 1U
  expect_invalid_tree(tree, InvalidPayload)
  tree.extras[reserved_index] = 0U
  tree.validate()
}
