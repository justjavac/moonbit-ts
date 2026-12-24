///|
/// Store an index type and its base in the ordinary two-child layout.
pub fn Builder::indexed_access_type(
  self : Builder,
  base : NodeId,
  index : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  let recovered = (flags & RECOVERED) != 0U
  if !self.kind(base).is_type_child(recovered) ||
    !self.kind(index).is_type_child(recovered) {
    raise InvalidPayload
  }
  self.two_children(IndexedAccessType, base, index, span, 0U, flags)
}

///|
/// A conditional stores its four mandatory type children in one cold record.
pub fn Builder::conditional_type(
  self : Builder,
  check : NodeId,
  constraint : NodeId,
  consequent : NodeId,
  alternate : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(ConditionalType, flags, span)
  let offset = self.extras.length()
  if 4 > self.max_extras - offset {
    raise CapacityLimit
  }
  let recovered = (flags & RECOVERED) != 0U
  if !self.kind(check).is_type_child(recovered) ||
    !self.kind(constraint).is_type_child(recovered) ||
    !self.kind(consequent).is_type_child(recovered) ||
    !self.kind(alternate).is_type_child(recovered) {
    raise InvalidPayload
  }
  self.extras.push(check.raw())
  self.extras.push(constraint.raw())
  self.extras.push(consequent.raw())
  self.extras.push(alternate.raw())
  self.append(
    ConditionalType,
    offset.reinterpret_as_uint(),
    0U,
    0U,
    span,
    flags,
  )
}

///|
/// An inferred parameter may carry a constraint in its own type record.
pub fn Builder::infer_type(
  self : Builder,
  parameter : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if !(self.data(parameter) is TypeParameter(_, _, None)) {
    raise InvalidPayload
  }
  self.one_child(InferType, parameter, span, 0U, 0U, flags)
}

///|
fn project_conditional_type(
  node : HotNode,
  extras : Array[UInt32],
) -> NodeData raise AstError {
  if node.p1 != 0U || node.p2 != 0U {
    raise InvalidPayload
  }
  let offset = payload_range(extras, node.p0, 4U).start()
  ConditionalType(
    NodeId(extras[offset]),
    NodeId(extras[offset + 1]),
    NodeId(extras[offset + 2]),
    NodeId(extras[offset + 3]),
  )
}
