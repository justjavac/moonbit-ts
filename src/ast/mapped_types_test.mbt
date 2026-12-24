///|
test "mapped builder validates key and optional slots before appending four extras" {
  let builder = @ast.Builder(source(b"K number"), max_extras=6)
  let key_span : @source.Span = { start: 0, end: 1, }
  let span : @source.Span = { start: 0, end: 8, }
  let name = builder.identifier(key_span, role=Binding)
  let value = builder.keyword_type(Number, { start: 2, end: 8, })
  let parameter = builder.type_parameter(name, Some(value), None, span)
  let empty = builder.list([])
  expect_error(
    () => ignore(builder.mapped_type(name, None, None, empty, span)),
    InvalidPayload,
  )
  expect_error(
    () => ignore(builder.mapped_type(parameter, Some(name), None, empty, span)),
    InvalidPayload,
  )
  let mapped = builder.mapped_type(
    parameter,
    None,
    Some(value),
    empty,
    span,
    readonly_modifier=Add,
    optional=Remove,
  )
  let binding = builder.typed_declarator(name, mapped, None, span)
  let statement = builder.variables(Let, builder.list([binding]), span)
  let tree = builder.finish(
    builder.program(builder.list([statement]), span, lang=TypeScript),
  )
  tree.validate()
  assert_eq(tree.extras_count(), 6)
  assert_eq(
    tree.data(mapped),
    MappedType(parameter, None, Some(value), empty, Add, Remove),
  )
}
