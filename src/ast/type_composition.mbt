///|
/// TypeScript prefix operators stored as scalar payloads.
#derive(Debug, Eq)
pub(all) enum TypeOperator {
  Keyof
  Unique
  Readonly
}

///|
fn TypeOperator::id(self : TypeOperator) -> UInt32 {
  match self {
    Keyof => 1U
    Unique => 2U
    Readonly => 3U
  }
}

///|
fn TypeOperator::from_id(id : UInt32) -> TypeOperator? {
  match id {
    1U => Some(Keyof)
    2U => Some(Unique)
    3U => Some(Readonly)
    _ => None
  }
}

///|
/// Type operators have word spelling and need a token separator in output.
pub fn TypeOperator::spelling(self : TypeOperator) -> Bytes {
  match self {
    Keyof => b"keyof"
    Unique => b"unique"
    Readonly => b"readonly"
  }
}

///|
fn literal_type_value(
  value : NodeData,
  kind : (NodeId) -> NodeKind raise AstError,
) -> Bool raise AstError {
  match value {
    NumericLiteral(_)
    | BigIntLiteral(_)
    | StringLiteral(_)
    | BooleanLiteral(_) => true
    UnaryExpression(number, Negate) =>
      kind(number) is (NumericLiteral | BigIntLiteral)
    _ => false
  }
}

///|
/// Wrap an existing literal or a negated numeric/bigint literal as a type.
pub fn Builder::literal_type(
  self : Builder,
  value : NodeId,
  span : @source.Span,
) -> NodeId raise AstError {
  if !literal_type_value(self.data(value), id => self.kind(id)) {
    raise InvalidPayload
  }
  self.one_child(LiteralType, value, span, 0U, 0U, 0U)
}

///|
/// Store the explicit parentheses around a type independently of expression options.
pub fn Builder::parenthesized_type(
  self : Builder,
  child : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.type_child(ParenthesizedType, child, span, 0U, flags)
}

///|
/// Append an array type whose element is its sole semantic child.
pub fn Builder::array_type(
  self : Builder,
  child : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.type_child(ArrayType, child, span, 0U, flags)
}

///|
/// Append a prefix type operator and its operand without an extras record.
pub fn Builder::type_operator(
  self : Builder,
  operator : TypeOperator,
  child : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.type_child(TypeOperator, child, span, operator.id(), flags)
}

///|
fn Builder::type_child(
  self : Builder,
  kind : NodeKind,
  child : NodeId,
  span : @source.Span,
  metadata : UInt32,
  flags : UInt32,
) -> NodeId raise AstError {
  if !self.kind(child).is_type_child((flags & RECOVERED) != 0U) {
    raise InvalidPayload
  }
  self.one_child(kind, child, span, metadata, 0U, flags)
}

///|
/// Append source-ordered union members. A leading bar permits a single member.
pub fn Builder::union_type(
  self : Builder,
  types : IndexRange,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.type_list(UnionType, types, span, flags)
}

///|
/// Append source-ordered intersection members. A leading ampersand permits one.
pub fn Builder::intersection_type(
  self : Builder,
  types : IndexRange,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.type_list(IntersectionType, types, span, flags)
}

///|
fn Builder::type_list(
  self : Builder,
  kind : NodeKind,
  types : IndexRange,
  span : @source.Span,
  flags : UInt32,
) -> NodeId raise AstError {
  if types.length() == 0 {
    raise InvalidPayload
  }
  if !types.fits(self.extras.length()) {
    raise InvalidRange
  }
  let node_count = self.hot.length().reinterpret_as_uint()
  let recovered = (flags & RECOVERED) != 0U
  for i in types.start()..<types.end() {
    let raw = self.extras.unsafe_get(i)
    if !(raw < node_count &&
      NodeKind::from_id(
        self.hot.unsafe_get(raw.reinterpret_as_int()).kind_flags & 0xffffU,
      )
      is Some(child) &&
      child.is_type_child(recovered)) {
      // Structural errors in any slot take priority over a wrong child kind.
      self.check_list(types)
      raise InvalidPayload
    }
  }
  self.append(
    kind,
    types.start().reinterpret_as_uint(),
    types.length().reinterpret_as_uint(),
    0U,
    span,
    flags,
  )
}
