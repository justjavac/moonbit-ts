///|
/// Append an array pattern with source-ordered targets and explicit elisions.
pub fn Builder::array_pattern(
  self : Builder,
  elements : IndexRange,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.list_record(ArrayPattern, elements, span, flags)
}

///|
/// Append an object pattern with source-ordered properties and optional rest.
pub fn Builder::object_pattern(
  self : Builder,
  properties : IndexRange,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.list_record(ObjectPattern, properties, span, flags)
}

///|
/// Append a rest target without copying its argument.
pub fn Builder::rest_element(
  self : Builder,
  argument : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.one_child(RestElement, argument, span, 0U, 0U, flags)
}

///|
/// Append a default target and its ordinary expression initializer.
pub fn Builder::assignment_pattern(
  self : Builder,
  left : NodeId,
  right : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.two_children(AssignmentPattern, left, right, span, 0U, flags)
}

///|
/// Append a pattern property; keys and default RHS keep their expression roles.
pub fn Builder::pattern_property(
  self : Builder,
  key : NodeId,
  value : NodeId,
  span : @source.Span,
  shorthand~ : Bool = false,
  computed~ : Bool = false,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if shorthand && computed {
    raise InvalidPayload
  }
  self.two_children(
    PatternProperty,
    key,
    value,
    span,
    (if shorthand { 1U } else { 0U }) | (if computed { 2U } else { 0U }),
    flags,
  )
}
