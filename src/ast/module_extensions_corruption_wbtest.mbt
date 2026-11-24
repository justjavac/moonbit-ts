///|
test "module raw words reject unknown phase encodings and preserve owning rewind" {
  let builder = Builder(
    @source.SourceText(b"a 'm'", file_id=@source.FileId::from_index(0).unwrap()),
  )
  let span : @source.Span = { start: 0, end: 5, }
  let source_node = builder.string_literal({ start: 2, end: 5, })
  let binding = builder.identifier({ start: 0, end: 1, }, role=Binding)
  let specifier = builder.import_default_specifier(binding, span)
  let specifiers = builder.list([specifier])
  let marker = builder.checkpoint()
  let provisional = builder.import_declaration(
    specifiers,
    source_node,
    span,
    phase=Source,
    attributes=LegacyAssert(builder.list([])),
  )
  assert_eq(builder.hot[provisional.raw().reinterpret_as_int()].p1, 2U)
  assert_eq(builder.hot[provisional.raw().reinterpret_as_int()].p2, 1U)
  builder.rewind(marker)
  let declared = builder.import_declaration(
    specifiers,
    source_node,
    span,
    phase=Source,
  )
  assert_eq(declared, provisional)
  let call = builder.import_expression(source_node, None, span, phase=Defer)
  let statement = builder.expression_statement(call, span)
  let tree = builder.finish(
    builder.program(builder.statement_list([declared, statement]), span),
  )
  tree.validate()
  for id in [declared, call] {
    let index = id.raw().reinterpret_as_int()
    let original = tree.hot[index]
    for phase in [3U, 0x7fffffffU, 0xffffffffU] {
      tree.hot[index] = { ..original, p2: phase, }
      expect_invalid_tree(tree, InvalidPayload)
      try tree.import_phase(id) catch {
        AstError::InvalidPayload => ()
        error => fail("unexpected corrupt phase \{Repr(error)}")
      } noraise {
        _ => fail("unknown phase encoding was projected")
      }
      tree.hot[index] = original
      tree.validate()
    }
  }
  let snapshot = tree.data(declared)
  for _ in 0..<32 {
    ignore(
      @source.SourceText(
        b"unrelated source",
        file_id=@source.FileId::from_index(1).unwrap(),
      ),
    )
  }
  assert_eq(tree.data(declared), snapshot)
  assert_eq(tree.import_phase(declared), Source)
  assert_eq(tree.import_phase(call), Defer)
  println("module-storage phase-corruptions=6 restored-trees=6 owning-rewind=1")
}
