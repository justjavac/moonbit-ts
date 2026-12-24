///|
fn Builder::type_slot(
  self : Builder,
  child : NodeId?,
  flags : UInt32,
) -> UInt32 raise AstError {
  if child is Some(id) {
    if !self.kind(id).is_type_child((flags & RECOVERED) != 0U) {
      raise InvalidPayload
    }
    id.raw()
  } else {
    NULL_NODE
  }
}

///|
fn Tree::validate_type_slot(
  self : Tree,
  child : NodeId?,
  recovered : Bool,
) -> Unit raise AstError {
  if child is Some(id) && !self.kind(id).is_type_child(recovered) {
    raise InvalidPayload
  }
}

///|
/// Append a generic parameter and its optional constraint and default type.
pub fn Builder::type_parameter(
  self : Builder,
  name : NodeId,
  constraint : NodeId?,
  default_type : NodeId?,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  let kind = self.kind(name)
  if kind != Identifier && !(kind == ErrorNode && (flags & RECOVERED) != 0U) {
    raise InvalidPayload
  }
  let constraint = self.type_slot(constraint, flags)
  let default_type = self.type_slot(default_type, flags)
  self.append(TypeParameter, name.raw(), constraint, default_type, span, flags)
}

///|
fn NodeKind::is_typed_parameter_binding(
  self : NodeKind,
  flags : UInt32,
) -> Bool {
  self == Identifier ||
  ((flags & THIS_PARAMETER) == 0U && self is (ArrayPattern | ObjectPattern)) ||
  ((flags & RECOVERED) != 0U && self == ErrorNode)
}

///|
fn valid_typed_parameter(
  annotation : NodeId?,
  initializer : NodeId?,
  flags : UInt32,
) -> Bool {
  let optional = (flags & PARAMETER_OPTIONAL) != 0U
  let rest = (flags & PARAMETER_REST) != 0U
  if (flags & THIS_PARAMETER) != 0U {
    return !rest && !optional && initializer is None
  }
  (optional || annotation is Some(_)) &&
  (
    (flags & RECOVERED) != 0U ||
    (!(optional && rest) && !((optional || rest) && initializer is Some(_)))
  )
}

///|
/// Append a parameter with TypeScript syntax using three direct child slots.
pub fn Builder::typed_parameter(
  self : Builder,
  binding : NodeId,
  annotation : NodeId?,
  initializer : NodeId?,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if !self.kind(binding).is_typed_parameter_binding(flags) ||
    !valid_typed_parameter(annotation, initializer, flags) {
    raise InvalidPayload
  }
  let annotation = self.type_slot(annotation, flags)
  let initializer = if initializer is Some(value) {
    self.check_child(value)
    value.raw()
  } else {
    NULL_NODE
  }
  self.append(
    TypedParameter,
    binding.raw(),
    annotation,
    initializer,
    span,
    flags,
  )
}
