///|
/// Append a TypeScript assertion. Angle assertions store the type first in
/// child order. All three forms expose the operand first in their projection.
pub fn Builder::type_assertion(
  self : Builder,
  kind : NodeKind,
  operand : NodeId,
  annotation : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if !(kind is (AsExpression | SatisfiesExpression | TypeAssertionExpression)) ||
    !self.kind(annotation).is_type_child((flags & RECOVERED) != 0U) {
    raise InvalidPayload
  }
  self.two_children(kind, operand, annotation, span, 0U, flags)
}

///|
/// Append a postfix non-null assertion with its original operand.
pub fn Builder::non_null(
  self : Builder,
  operand : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.one_child(NonNullExpression, operand, span, 0U, 0U, flags)
}

///|
/// Append a standalone instantiation and its source-ordered type arguments.
pub fn Builder::instantiation(
  self : Builder,
  operand : NodeId,
  types : IndexRange,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_type_arguments(types, flags)
  self.one_child(
    InstantiationExpression,
    operand,
    span,
    types.start().reinterpret_as_uint(),
    types.length().reinterpret_as_uint(),
    flags,
  )
}

///|
fn Builder::check_type_arguments(
  self : Builder,
  types : IndexRange,
  flags : UInt32,
) -> Unit raise AstError {
  self.check_list(types)
  for i in 0..<types.length() {
    if !self
      .kind(self.list_at(types, i))
      .is_type_child((flags & RECOVERED) != 0U) {
      raise InvalidPayload
    }
  }
}

///|
/// Typed calls, constructors and JSX tags share a cold record with their value-list count.
fn Builder::invocation_types(
  self : Builder,
  types : IndexRange,
  value_count : Int32,
  flags : UInt32,
) -> UInt32 raise AstError {
  self.check_type_arguments(types, flags)
  let offset = self.extras.length()
  if 3 > self.max_extras - offset {
    raise CapacityLimit
  }
  self.extras.push(types.start().reinterpret_as_uint())
  self.extras.push(types.length().reinterpret_as_uint())
  self.extras.push(value_count.reinterpret_as_uint())
  offset.reinterpret_as_uint()
}

///|
fn invocation_offset(
  extras : Array[UInt32],
  node : HotNode,
) -> Int32 raise AstError {
  let offset = node.p2.reinterpret_as_int()
  if offset < 0 || offset > extras.length() || 3 > extras.length() - offset {
    raise InvalidPayload
  }
  offset
}

///|
fn invocation_values(
  extras : Array[UInt32],
  node : HotNode,
) -> IndexRange raise AstError {
  let count = if ((node.kind_flags >> 16) & TYPE_ARGUMENTS_PRESENT) != 0U {
    extras[invocation_offset(extras, node) + 2]
  } else {
    node.p2
  }
  payload_range(extras, node.p1, count)
}

///|
fn recorded_type_arguments(
  extras : Array[UInt32],
  node : HotNode,
) -> IndexRange? raise AstError {
  if ((node.kind_flags >> 16) & TYPE_ARGUMENTS_PRESENT) == 0U {
    return None
  }
  let offset = invocation_offset(extras, node)
  Some(payload_range(extras, extras[offset], extras[offset + 1]))
}

///|
/// Return explicit type arguments on a call, constructor, tag or instantiation.
/// An explicit empty list returns Some. Other node kinds return None.
pub fn Tree::expression_type_arguments(
  self : Tree,
  id : NodeId,
) -> IndexRange? raise AstError {
  let node = self.record(id)
  match NodeKind::from_id(node.kind_flags & 0xffffU) {
    Some(InstantiationExpression) =>
      Some(payload_range(self.extras, node.p1, node.p2))
    Some(CallExpression | NewExpression | TaggedTemplateExpression) =>
      recorded_type_arguments(self.extras, node)
    Some(_) => None
    None => raise InvalidPayload
  }
}
