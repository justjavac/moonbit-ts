///|
test "AST checkpoint buffers stay lazy and nonce never wraps" {
  let source = @source.SourceText(
    b"a",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = Builder(source)
  assert_true(builder.active_checkpoints is None)
  assert_true(builder.edits is None)
  builder.checkpoint_nonce = 0xffffffffffffffffUL
  try builder.checkpoint() catch {
    CheckpointError::LimitExceeded => ()
    _ => fail("wrong nonce exhaustion error")
  } noraise {
    _ => fail("AST checkpoint nonce wrapped")
  }
  assert_true(builder.active_checkpoints is None)
  builder.checkpoint_nonce = 0UL
  for _ in 0..<128 {
    let checkpoint = builder.checkpoint()
    builder.commit(checkpoint)
  }
  assert_eq(builder.checkpoint_nonce, 128UL)
  assert_true(builder.active_checkpoints.unwrap().is_empty())
  assert_true(builder.edits is None)
}

///|
test "AST journal logs nested outer edits and bounds them before writing" {
  let source = @source.SourceText(
    b"a",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = Builder(source, max_nodes=2)
  let outer = builder.checkpoint()
  let id = builder.identifier({ start: 0, end: 1, })
  builder.set_identifier_role(id, Binding)
  assert_true(builder.edits is None)
  let inner = builder.checkpoint()
  builder.set_identifier_role(id, Reference)
  builder.set_identifier_role(id, Binding)
  let record = builder.hot[0]
  assert_eq(builder.edits.unwrap().length(), 2)
  try builder.recover_node(id) catch {
    AstError::CapacityLimit => ()
    _ => fail("wrong journal budget error")
  } noraise {
    _ => fail("journal exceeded its active entry budget")
  }
  assert_eq(builder.hot[0].kind_flags, record.kind_flags)
  assert_eq(builder.hot[0].p2, record.p2)
  builder.rewind(inner)
  assert_eq(builder.hot[0].p2, IdentifierRole::Binding.id())
  assert_eq(builder.edits.unwrap().length(), 0)
  builder.rewind(outer)
  assert_true(builder.hot.is_empty())
  assert_true(builder.spans.is_empty())
  assert_true(builder.extras.is_empty())
}
