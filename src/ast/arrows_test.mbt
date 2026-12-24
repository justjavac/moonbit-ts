///|
test "arrow fields flags stable identity and source ordered nullable children" {
  let source = @source.SourceText(
    b"T a R {}",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let types = builder.list([
    builder.identifier({ start: 0, end: 1, }, role=Name),
  ])
  let parameter = builder.identifier({ start: 2, end: 3, }, role=Binding)
  let parameters = builder.list([parameter])
  let return_type = builder.identifier({ start: 4, end: 5, }, role=Name)
  let block = builder.block(builder.list([]), { start: 6, end: 8, })
  let span : @source.Span = { start: 0, end: 8, }
  let arrow = builder.arrow_function(
    parameters,
    block,
    span,
    expression_body=false,
    type_parameters=types,
    return_type~,
    flags=@ast.ASYNC,
  )
  let expression = builder.arrow_function(
    builder.list([]),
    parameter,
    span,
    expression_body=true,
  )
  let tree = builder.finish(
    builder.program(builder.list([arrow, expression]), span),
  )
  tree.validate()
  assert_eq(@ast.SCHEMA_VERSION, 34U)
  assert_eq(@ast.NODE_KIND_COUNT, 144)
  assert_eq(@ast.NodeKind::ArrowFunctionExpression.id(), 64U)
  assert_eq(@ast.NodeKind::from_id(64U), Some(ArrowFunctionExpression))
  assert_false(@ast.NodeKind::ArrowFunctionExpression.is_statement_list_item())
  assert_eq(
    tree.data(arrow),
    @ast.NodeData::ArrowFunctionExpression(
      types,
      parameters,
      Some(return_type),
      block,
      false,
    ),
  )
  assert_eq(tree.flags(arrow), @ast.ASYNC)
  assert_eq(tree.flags(expression), @ast.ARROW_EXPRESSION_BODY)
  assert_eq(tree.child_count(arrow), 4)
  assert_eq(tree.child_at(arrow, 0), tree.list_at(types, 0))
  assert_eq(tree.child_at(arrow, 1), parameter)
  assert_eq(tree.child_at(arrow, 2), return_type)
  assert_eq(tree.child_at(arrow, 3), block)
  assert_eq(tree.child_count(expression), 1)
  assert_eq(tree.child_at(expression, 0), parameter)
  assert_eq(builder.data(arrow), tree.data(arrow))
  try
    builder.arrow_function(parameters, block, span, expression_body=false)
  catch {
    @ast.AstError::FrozenBuilder => ()
    _ => fail("wrong frozen arrow error")
  } noraise {
    _ => fail("mutated a published arrow tree")
  }
}

///|
test "arrow builder rejects mismatched body bits generators and reserved flags" {
  let source = @source.SourceText(
    b"a{}",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let span : @source.Span = { start: 0, end: 3, }
  let name = builder.identifier({ start: 0, end: 1, })
  let block = builder.block(builder.list([]), { start: 1, end: 3, })
  let empty = builder.list([])
  for (body, expression_body) in [(name, false), (block, true)] {
    try builder.arrow_function(empty, body, span, expression_body~) catch {
      @ast.AstError::InvalidPayload => ()
      _ => fail("wrong arrow body kind error")
    } noraise {
      _ => fail("accepted inconsistent arrow body")
    }
  }
  for flags in [@ast.GENERATOR, @ast.ARROW_EXPRESSION_BODY, 16384U] {
    try
      builder.arrow_function(empty, block, span, expression_body=false, flags~)
    catch {
      @ast.AstError::InvalidFlags(_) => ()
      _ => fail("wrong arrow flag error")
    } noraise {
      _ => fail("accepted invalid arrow flag")
    }
  }
  let arrow = builder.arrow_function(empty, block, span, expression_body=false)
  assert_eq(arrow.raw(), 2U)
}
