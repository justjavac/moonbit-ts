///|
test "v2 corrupt scalar words operator roles and reserved payloads fail safely" {
  let input = @source.SourceText(
    b"abcdefghijklmnop",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let whole : @source.Span = { start: 0, end: input.length(), }
  let builder = Builder(input)
  let name = builder.identifier({ start: 0, end: 1, })
  let yes = builder.boolean_literal(true, { start: 1, end: 2, })
  let unary = builder.unary(name, Negate, whole)
  let update = builder.update(name, Increment, whole)
  let link = builder.member_access(name, name, whole)
  let property = builder.property(name, name, whole)
  let this_value = builder.this_expression(whole)
  let regexp = builder.regexp_literal({ start: 1, end: 2, }, 0U, whole)
  let head = builder.template_element({ start: 2, end: 3, }, Head, {
    start: 1,
    end: 4,
  })
  let tail = builder.template_element({ start: 6, end: 7, }, Tail, {
    start: 5,
    end: 8,
  })
  let quasis = builder.list([head, tail])
  let expressions = builder.list([name])
  let template = builder.template_literal(quasis, expressions, whole)
  let tagged = builder.tagged_template(name, template, whole)
  let root = builder.program(
    builder.list([
      yes, unary, update, link, property, this_value, regexp, template, tagged,
    ]),
    whole,
  )
  let tree = builder.finish(root)
  let corruptions = [
    (yes, 2U, 0U, 0U),
    (unary, name.raw(), Operator::Add.id(), 0U),
    (update, name.raw(), Operator::Increment.id(), 2U),
    (link, name.raw(), name.raw(), 4U),
    (property, name.raw(), name.raw(), 3U),
    (name, 0U, 1U, 3U),
    (this_value, 0U, 1U, 0U),
    (regexp, 1U, 2U, 256U),
    (head, 2U, 3U, 8U),
    (template, 0xffffffffU, 0U, 0U),
    (tagged, name.raw(), yes.raw(), 0U),
  ]
  for (id, p0, p1, p2) in corruptions {
    let index = id.raw().reinterpret_as_int()
    let original = tree.hot[index]
    tree.hot[index] = { kind_flags: original.kind_flags, p0, p1, p2, }
    expect_invalid_tree(tree, InvalidPayload)
    tree.hot[index] = original
    tree.validate()
  }
  let first = tree.hot[template.raw().reinterpret_as_int()].p0.reinterpret_as_int()
  let old_length = tree.extras[first + 3]
  tree.extras[first + 3] = 0U
  expect_invalid_tree(tree, InvalidPayload)
  tree.extras[first + 3] = old_length
  tree.validate()
}
