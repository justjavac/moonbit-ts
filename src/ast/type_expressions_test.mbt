///|
test "typed invocation validation leaves hot and extra frontiers intact after failure" {
  let source = @source.SourceText(
    b"f<number>(x)",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source, max_extras=6)
  let span : @source.Span = { start: 0, end: 12, }
  let callee = builder.identifier({ start: 0, end: 1, })
  let annotation = builder.keyword_type(Number, { start: 2, end: 8, })
  let argument = builder.identifier({ start: 10, end: 11, })
  let types = builder.list([annotation])
  let values = builder.list([argument])
  try builder.call(callee, values, span, types=values) catch {
    InvalidPayload => ()
    error => raise error
  } noraise {
    _ => fail("accepted a value node as a type argument")
  }
  let call = builder.call(callee, values, span, types~)
  assert_eq(call.raw(), argument.raw() + 1U)
  try builder.call(callee, values, span, types~) catch {
    CapacityLimit => ()
    error => raise error
  } noraise {
    _ => fail("typed invocation exceeded extra budget")
  }
  let statement = builder.expression_statement(call, span)
  assert_eq(statement.raw(), call.raw() + 1U)
  let root = builder.program(builder.list([statement]), span, lang=TypeScript)
  let tree = builder.finish(root)
  tree.validate()
  assert_eq(tree.extras_count(), 6)
  assert_eq(tree.child_count(call), 3)
  assert_eq(tree.child_at(call, 0), callee)
  assert_eq(tree.child_at(call, 1), annotation)
  assert_eq(tree.child_at(call, 2), argument)
  assert_eq(tree.expression_type_arguments(call), Some(types))
  assert_eq(tree.data(call), CallExpression(callee, values, false))
}
