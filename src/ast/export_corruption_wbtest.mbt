///|
test "export storage rejects corrupt records presence ranges roles coupled fields and forward children" {
  let source = @source.SourceText(
    b"a 'm' 'v'",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let span : @source.Span = { start: 0, end: 9, }
  let builder = Builder(source)
  let module_source = builder.string_literal({ start: 2, end: 5, })
  let name = builder.identifier({ start: 0, end: 1, }, role=Name)
  let reference = builder.identifier({ start: 0, end: 1, }, role=Reference)
  let value = builder.string_literal({ start: 6, end: 9, })
  let local_spec = builder.export_specifier(reference, name, span)
  let remote_spec = builder.export_specifier(name, name, span)
  let attribute = builder.import_attribute(name, value, span)
  let attrs : ImportAttributes = Present(builder.list([attribute]))
  let named = builder.export_named_declaration(
    builder.list([remote_spec]),
    span,
    source=Present(module_source),
    attributes=attrs,
  )
  let local_export = builder.export_named_declaration(
    builder.list([local_spec]),
    span,
  )
  let star = builder.export_all_declaration(
    module_source,
    span,
    exported=Present(name),
    attributes=attrs,
  )
  let default_export = builder.export_default_declaration(reference, span)
  let later_source = builder.string_literal({ start: 2, end: 5, })
  let tree = builder.finish(
    builder.program(
      builder.statement_list([named, local_export, star, default_export]),
      span,
    ),
  )
  tree.validate()
  let mut checks = 0
  for id in [named, star] {
    let index = id.raw().reinterpret_as_int()
    let saved = tree.hot[index]
    for
      record in [
        { ..saved, p0: 0xffffffffU, },
        { ..saved, p0: tree.extras.length().reinterpret_as_uint(), },
        { ..saved, p1: 2U, },
        { ..saved, p2: 1U, },
      ] {
      tree.hot[index] = record
      expect_invalid_tree(tree, InvalidPayload)
      tree.hot[index] = saved
      tree.validate()
      checks += 1
    }
  }
  let named_first = tree.hot[named.raw().reinterpret_as_int()].p0.reinterpret_as_int()
  let star_first = tree.hot[star.raw().reinterpret_as_int()].p0.reinterpret_as_int()
  for
    (offset, changed, error) in [
      (named_first, 0xfffffffeU, AstError::InvalidPayload),
      (named_first + 1, 0xffffffffU, InvalidRange),
      (named_first + 2, 0xffffffffU, InvalidRange),
      (named_first + 3, 0xfffffffeU, InvalidPayload),
      (named_first + 3, name.raw(), InvalidPayload),
      (named_first + 3, later_source.raw(), InvalidNode(later_source)),
      (named_first + 4, 0xffffffffU, InvalidRange),
      (named_first + 5, 0xffffffffU, InvalidRange),
      (star_first, 0xfffffffeU, InvalidPayload),
      (star_first, reference.raw(), InvalidPayload),
      (star_first + 1, NULL_NODE, InvalidPayload),
      (star_first + 1, name.raw(), InvalidPayload),
      (star_first + 1, later_source.raw(), InvalidNode(later_source)),
      (star_first + 2, 0xffffffffU, InvalidRange),
      (star_first + 3, 0xffffffffU, InvalidRange),
    ] {
    let saved = tree.extras[offset]
    tree.extras[offset] = changed
    expect_invalid_tree(tree, error)
    tree.extras[offset] = saved
    tree.validate()
    checks += 1
  }
  let local_first = tree.hot[local_export.raw().reinterpret_as_int()].p0.reinterpret_as_int()
  for offset in [local_first + 4, local_first + 5] {
    tree.extras[offset] = 1U
    expect_invalid_tree(tree, InvalidPayload)
    tree.extras[offset] = 0U
    tree.validate()
    checks += 1
  }
  for id in [local_spec, remote_spec, default_export] {
    let index = id.raw().reinterpret_as_int()
    let saved = tree.hot[index]
    tree.hot[index] = { ..saved, p2: 1U, }
    expect_invalid_tree(tree, InvalidPayload)
    tree.hot[index] = saved
    tree.validate()
    checks += 1
  }
  let index = default_export.raw().reinterpret_as_int()
  let saved = tree.hot[index]
  tree.hot[index] = { ..saved, p1: 1U, }
  expect_invalid_tree(tree, InvalidPayload)
  tree.hot[index] = saved
  tree.validate()
  checks += 1
  let index = reference.raw().reinterpret_as_int()
  let saved = tree.hot[index]
  tree.hot[index] = { ..saved, p2: IdentifierRole::Binding.id(), }
  expect_invalid_tree(tree, InvalidPayload)
  tree.hot[index] = saved
  tree.validate()
  checks += 1
  assert_eq(checks, 30)
  println("static-export-storage corruptions=30 restored-trees=30")
}

///|
test "export cold records rewind atomically and published owning trees survive churn" {
  let source = @source.SourceText(
    b"'m'",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let span : @source.Span = { start: 0, end: 3, }
  let builder = Builder(source)
  let module_source = builder.string_literal(span)
  let checkpoint = builder.checkpoint()
  let provisional = builder.export_named_declaration(
    builder.list([]),
    span,
    source=Present(module_source),
    attributes=Present(builder.list([])),
  )
  ignore(builder.export_all_declaration(module_source, span))
  assert_eq(builder.extras.length(), 10)
  builder.rewind(checkpoint)
  assert_eq(builder.extras.length(), 0)
  let committed = builder.export_named_declaration(
    builder.list([]),
    span,
    source=Present(module_source),
  )
  assert_eq(committed, provisional)
  let tree = builder.finish(
    builder.program(builder.statement_list([committed]), span),
  )
  let payload = tree.data(committed)
  for _ in 0..<64 {
    ignore(
      @source.SourceText(
        b"churn",
        file_id=@source.FileId::from_index(1).unwrap(),
      ),
    )
  }
  assert_eq(tree.data(committed), payload)
  assert_eq(tree.source().bytes(), b"'m'")
  tree.validate()
  try builder.export_all_declaration(module_source, span) catch {
    FrozenBuilder => ()
    error => fail("unexpected frozen export error \{Repr(error)}")
  } noraise {
    _ => fail("published export buffers were mutable")
  }
  println("static-export-storage rewind-words=10 owning-snapshots=1")
}
