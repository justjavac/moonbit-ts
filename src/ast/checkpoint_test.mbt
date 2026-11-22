///|
test "AST transactions restore nested edits and candidate buffer frontiers" {
  let source = @source.SourceText(
    b"[a,...rest]",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let prefix = builder.identifier({ start: 1, end: 2, })
  let outer = builder.checkpoint()
  let name = builder.identifier({ start: 1, end: 2, })
  let rest_name = builder.identifier({ start: 6, end: 10, })
  let rest = builder.spread(rest_name, { start: 3, end: 10, })
  let values = builder.list([name, rest])
  let cover = builder.array_expression(values, { start: 0, end: 11, })
  let before = builder.data(cover)
  let nested = builder.checkpoint()
  builder.set_identifier_role(name, Binding)
  builder.set_identifier_role(rest_name, Binding)
  builder.reinterpret_pattern(rest)
  builder.reinterpret_pattern(cover)
  let younger = builder.checkpoint()
  builder.recover_node(cover)
  builder.recover_node(name, span={ start: 0, end: 3, })
  builder.commit(younger)
  assert_eq(builder.kind(cover), @ast.NodeKind::ErrorNode)
  builder.rewind(nested)
  assert_eq(builder.data(cover), before)
  assert_eq(builder.kind(rest), @ast.NodeKind::SpreadElement)
  assert_eq(
    builder.data(name),
    @ast.NodeData::Identifier({ start: 1, end: 2, }),
  )
  assert_eq(builder.span(cover), { start: 0, end: 11, })
  assert_eq(builder.span(name), { start: 1, end: 2, })
  assert_eq(builder.list_at(values, 1), rest)
  try builder.commit(younger) catch {
    @ast.CheckpointError::Expired => ()
    _ => fail("wrong stale nested error")
  } noraise {
    _ => fail("reused nested handle")
  }
  let nested = builder.checkpoint()
  builder.set_identifier_role(name, Binding)
  builder.commit(nested)
  builder.rewind(outer)
  try builder.data(cover) catch {
    @ast.AstError::InvalidNode(_) => ()
    _ => fail("wrong discarded NodeId error")
  } noraise {
    _ => fail("read discarded NodeId")
  }
  let replacement = builder.identifier({ start: 1, end: 2, })
  assert_eq(replacement.raw(), name.raw())
  let tree = builder.finish(
    builder.program(builder.list([prefix, replacement]), { start: 0, end: 11, }),
  )
  tree.validate()
  assert_eq(tree.node_count(), 3)
}

///|
test "AST transaction misuse leaves candidates and committed prefix unchanged" {
  let source = @source.SourceText(
    b"ab",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let other = @ast.Builder(source)
  let prefix = builder.identifier({ start: 0, end: 1, })
  let outer = builder.checkpoint()
  let name = builder.identifier({ start: 1, end: 2, })
  let nested = builder.checkpoint()
  let foreign = other.checkpoint()
  try builder.rewind(foreign) catch {
    @ast.CheckpointError::ForeignBuilder => ()
    _ => fail("wrong foreign owner error")
  } noraise {
    _ => fail("accepted foreign owner")
  }
  try builder.preflight_checkpoint(outer, latest=true) catch {
    @ast.CheckpointError::NotLatest => ()
    _ => fail("wrong latest rule error")
  } noraise {
    _ => fail("accepted non-latest preflight")
  }
  try builder.commit(outer) catch {
    @ast.CheckpointError::NotLatest => ()
    _ => fail("wrong latest commit error")
  } noraise {
    _ => fail("committed non-latest")
  }
  try builder.set_identifier_role(prefix, Binding) catch {
    @ast.AstError::CommittedNode(id) => assert_eq(id, prefix)
    _ => fail("wrong committed-prefix error")
  } noraise {
    _ => fail("edited committed prefix")
  }
  assert_eq(
    builder.data(prefix),
    @ast.NodeData::Identifier({ start: 0, end: 1, }),
  )
  builder.set_identifier_role(name, Binding)
  let root = builder.program(builder.list([prefix, name]), { start: 0, end: 2, })
  try builder.finish(root) catch {
    @ast.AstError::OpenTransactions => ()
    _ => fail("wrong open transaction error")
  } noraise {
    _ => fail("published open transaction")
  }
  builder.preflight_checkpoint(nested, latest=true)
  builder.commit(nested)
  builder.commit(outer)
  let next = builder.checkpoint()
  try builder.rewind(outer) catch {
    @ast.CheckpointError::Expired => ()
    _ => fail("wrong ABA handle error")
  } noraise {
    _ => fail("ABA reused an expired handle")
  }
  builder.commit(next)
  let tree = builder.finish(root)
  tree.validate()
  assert_eq(tree.identifier_role(name), @ast.IdentifierRole::Binding)
  try builder.checkpoint() catch {
    @ast.CheckpointError::FrozenBuilder => ()
    _ => fail("wrong frozen checkpoint error")
  } noraise {
    _ => fail("began a frozen transaction")
  }
}

///|
test "AST transaction depth and invalid constructor limits are checked" {
  let source = @source.SourceText(
    b"a",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source, max_checkpoints=1)
  let checkpoint = builder.checkpoint()
  try builder.checkpoint() catch {
    @ast.CheckpointError::LimitExceeded => ()
    _ => fail("wrong checkpoint depth error")
  } noraise {
    _ => fail("exceeded checkpoint depth")
  }
  builder.rewind(checkpoint)
  let builder = @ast.Builder(source, max_checkpoints=0)
  try builder.checkpoint() catch {
    @ast.CheckpointError::LimitExceeded => ()
    _ => fail("wrong disabled checkpoint error")
  } noraise {
    _ => fail("began disabled transaction")
  }
  try @ast.Builder(source, max_checkpoints=-1) catch {
    @ast.AstError::CapacityLimit => ()
    _ => fail("wrong negative capacity error")
  } noraise {
    _ => fail("accepted negative checkpoint capacity")
  }
}

///|
test "recovery extents validate before changing candidate records and restore spans" {
  let source = @source.SourceText(
    b"(a)",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let outer = builder.checkpoint()
  let name = builder.identifier({ start: 1, end: 2, })
  let inner = builder.checkpoint()
  try builder.recover_node(name, span={ start: 0, end: 4, }) catch {
    @ast.AstError::InvalidSpan(_) => ()
    _ => fail("wrong recovery extent error")
  } noraise {
    _ => fail("accepted out of source recovery extent")
  }
  assert_eq(builder.kind(name), @ast.NodeKind::Identifier)
  assert_eq(builder.span(name), { start: 1, end: 2, })
  builder.recover_node(name, span={ start: 0, end: 3, })
  assert_eq(builder.kind(name), @ast.NodeKind::ErrorNode)
  assert_eq(builder.span(name), { start: 0, end: 3, })
  builder.rewind(inner)
  assert_eq(builder.kind(name), @ast.NodeKind::Identifier)
  assert_eq(builder.span(name), { start: 1, end: 2, })
  builder.commit(outer)
}
