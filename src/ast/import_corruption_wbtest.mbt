///|
test "import storage rejects invalid records presence reserved slots ranges roles and forward children" {
  let source = @source.SourceText(
    b"a 'm' 'v'",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let span : @source.Span = { start: 0, end: 9, }
  let builder = Builder(source)
  let source_node = builder.string_literal({ start: 2, end: 5, })
  let name = builder.identifier({ start: 0, end: 1, }, role=Name)
  let binding = builder.identifier({ start: 0, end: 1, }, role=Binding)
  let value = builder.string_literal({ start: 6, end: 9, })
  let specifier = builder.import_specifier(name, binding, span)
  let attribute = builder.import_attribute(name, value, span)
  let declared = builder.import_declaration(
    builder.list([specifier]),
    source_node,
    span,
    attributes=Present(builder.list([attribute])),
  )
  let later_source = builder.string_literal({ start: 2, end: 5, })
  let absent = builder.import_declaration(builder.list([]), source_node, span)
  let tree = builder.finish(
    builder.program(builder.statement_list([declared, absent]), span),
  )
  tree.validate()
  let index = declared.raw().reinterpret_as_int()
  let original = tree.hot[index]
  let mut checks = 0
  for
    (p0, p1, p2, error) in [
      (0xffffffffU, original.p1, 0U, AstError::InvalidPayload),
      (
        tree.extras.length().reinterpret_as_uint(),
        original.p1,
        0U,
        InvalidPayload,
      ),
      (original.p0, 2U, 0U, InvalidPayload),
      (original.p0, original.p1, 1U, InvalidPayload),
    ] {
    tree.hot[index] = { ..original, p0, p1, p2, }
    expect_invalid_tree(tree, error)
    tree.hot[index] = original
    tree.validate()
    checks += 1
  }
  let first = original.p0.reinterpret_as_int()
  for
    (offset, changed, error) in [
      (0, 0xffffffffU, AstError::InvalidRange),
      (1, 0xffffffffU, InvalidRange),
      (2, NULL_NODE, InvalidNode(NodeId(NULL_NODE))),
      (2, name.raw(), InvalidPayload),
      (2, tree.root().raw(), InvalidPayload),
      (2, later_source.raw(), InvalidNode(later_source)),
      (3, 0xffffffffU, InvalidRange),
      (4, 0xffffffffU, InvalidRange),
    ] {
    let saved = tree.extras[first + offset]
    tree.extras[first + offset] = changed
    expect_invalid_tree(tree, error)
    tree.extras[first + offset] = saved
    tree.validate()
    checks += 1
  }
  let absent_first = tree.hot[absent.raw().reinterpret_as_int()].p0.reinterpret_as_int()
  tree.extras[absent_first + 3] = 1U
  expect_invalid_tree(tree, InvalidPayload)
  tree.extras[absent_first + 3] = 0U
  checks += 1
  for id in [specifier, attribute] {
    let index = id.raw().reinterpret_as_int()
    let original = tree.hot[index]
    tree.hot[index] = { ..original, p2: 1U, }
    expect_invalid_tree(tree, InvalidPayload)
    tree.hot[index] = original
    tree.validate()
    checks += 1
  }
  for id in [name, binding] {
    let index = id.raw().reinterpret_as_int()
    let original = tree.hot[index]
    tree.hot[index] = { ..original, p2: IdentifierRole::Reference.id(), }
    expect_invalid_tree(tree, InvalidPayload)
    tree.hot[index] = original
    tree.validate()
    checks += 1
  }
  assert_eq(checks, 17)
  println("imports-storage corruptions=17 restored-trees=17")
}

///|
test "native import buffers rewind new cold records and keep released owning snapshots immutable" {
  let source = @source.SourceText(
    b"'m'",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let span : @source.Span = { start: 0, end: 3, }
  let builder = Builder(source)
  let source_node = builder.string_literal(span)
  let checkpoint = builder.checkpoint()
  let provisional = builder.import_declaration(
    builder.list([]),
    source_node,
    span,
    attributes=Present(builder.list([])),
  )
  assert_eq(builder.extras.length(), 5)
  builder.rewind(checkpoint)
  assert_eq(builder.extras.length(), 0)
  let committed = builder.import_declaration(
    builder.list([]),
    source_node,
    span,
  )
  assert_eq(committed, provisional)
  let tree = builder.finish(
    builder.program(builder.statement_list([committed]), span),
  )
  let data = tree.data(committed)
  for _ in 0..<64 {
    ignore(
      @source.SourceText(
        b"churn",
        file_id=@source.FileId::from_index(2).unwrap(),
      ),
    )
  }
  assert_eq(tree.data(committed), data)
  assert_eq(tree.source().bytes(), b"'m'")
  tree.validate()
  try
    builder.import_declaration(
      IndexRange::checked(0, 0, 0).unwrap(),
      source_node,
      span,
    )
  catch {
    FrozenBuilder => ()
    error => fail("unexpected frozen import builder error \{Repr(error)}")
  } noraise {
    _ => fail("published import buffers were mutable")
  }
  println("imports-storage rewind-cold-records=1 owning-snapshots=1")
}
