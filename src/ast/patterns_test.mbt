///|
test "pattern fields retain explicit elisions rest defaults and source order" {
  let source = @source.SourceText(
    b"[a=1,,...rest]",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let name = builder.identifier({ start: 1, end: 2, }, role=Binding)
  let number = builder.number({ start: 3, end: 4, })
  let default_value = builder.assignment_pattern(name, number, {
    start: 1,
    end: 4,
  })
  let hole = builder.array_hole({ start: 5, end: 5, })
  let rest_name = builder.identifier({ start: 9, end: 13, }, role=Binding)
  let rest = builder.rest_element(rest_name, { start: 6, end: 13, })
  let values = builder.list([default_value, hole, rest])
  let pattern = builder.array_pattern(values, { start: 0, end: 14, })
  let tree = builder.finish(
    builder.program(builder.list([pattern]), { start: 0, end: 14, }),
  )
  tree.validate()
  assert_eq(tree.data(pattern), @ast.NodeData::ArrayPattern(values))
  assert_eq(tree.child_count(pattern), 3)
  assert_eq(tree.child_at(pattern, 0), default_value)
  assert_eq(tree.child_at(pattern, 1), hole)
  assert_eq(tree.child_at(pattern, 2), rest)
  assert_eq(tree.child_at(default_value, 0), name)
  assert_eq(tree.child_at(default_value, 1), number)
  assert_eq(tree.child_at(rest, 0), rest_name)
  assert_eq(tree.identifier_role(rest_name), @ast.IdentifierRole::Binding)
  assert_eq(builder.data(pattern), tree.data(pattern))
  assert_eq(@ast.SCHEMA_VERSION, 34U)
  assert_eq(@ast.NODE_KIND_COUNT, 144)
  for
    (kind, raw) in [
      (@ast.NodeKind::ArrayPattern, 58U),
      (ObjectPattern, 59U),
      (RestElement, 60U),
      (AssignmentPattern, 61U),
      (PatternProperty, 62U),
    ] {
    assert_eq(kind.id(), raw)
    assert_eq(@ast.NodeKind::from_id(raw), Some(kind))
    assert_false(kind.is_statement_list_item())
  }
}

///|
test "unpublished cover edits preserve IDs and freeze all aliases at finish" {
  let source = @source.SourceText(
    b"[a,...rest]",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let name = builder.identifier({ start: 1, end: 2, })
  let rest_name = builder.identifier({ start: 6, end: 10, })
  let rest = builder.spread(rest_name, { start: 3, end: 10, })
  let values = builder.list([name, rest])
  let pattern = builder.array_expression(values, { start: 0, end: 11, })
  builder.set_identifier_role(name, Binding)
  builder.set_identifier_role(rest_name, Binding)
  builder.reinterpret_pattern(rest)
  builder.reinterpret_pattern(pattern)
  builder.reinterpret_pattern(pattern)
  assert_eq(builder.span(pattern), { start: 0, end: 11, })
  assert_eq(builder.list_at(values, 1), rest)
  let tree = builder.finish(
    builder.program(builder.list([pattern]), { start: 0, end: 11, }),
  )
  tree.validate()
  let before = tree.data(pattern)
  let frozen = try {
    builder.reinterpret_pattern(pattern)
    false
  } catch {
    @ast.AstError::FrozenBuilder => true
    _ => false
  }
  assert_true(frozen)
  let frozen_role = try {
    builder.set_identifier_role(name, Reference)
    false
  } catch {
    @ast.AstError::FrozenBuilder => true
    _ => false
  }
  assert_true(frozen_role)
  let frozen_recovery = try {
    builder.recover_node(pattern)
    false
  } catch {
    @ast.AstError::FrozenBuilder => true
    _ => false
  }
  assert_true(frozen_recovery)
  assert_eq(tree.data(pattern), before)
  assert_eq(tree.identifier_role(name), @ast.IdentifierRole::Binding)
}

///|
test "invalid cover conversion is atomic and recovery clears obsolete payloads" {
  let source = @source.SourceText(
    b"a+=b",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let name = builder.identifier({ start: 0, end: 1, })
  let value = builder.identifier({ start: 3, end: 4, })
  let compound = builder.assignment(
    name,
    value,
    { start: 0, end: 4, },
    operator=AddAssign,
  )
  let before = builder.data(compound)
  let rejected = try {
    builder.reinterpret_pattern(compound)
    false
  } catch {
    @ast.AstError::InvalidPayload => true
    _ => false
  }
  assert_true(rejected)
  assert_eq(builder.data(compound), before)
  builder.recover_node(compound)
  let tree = builder.finish(
    builder.program(builder.list([compound]), { start: 0, end: 4, }),
  )
  tree.validate()
  assert_eq(tree.kind(compound), @ast.NodeKind::ErrorNode)
  assert_eq(tree.child_count(compound), 0)
  assert_eq(tree.span(compound), { start: 0, end: 4, })
}
