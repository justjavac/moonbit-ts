///|
fn NodeKind::is_type_signature(self : NodeKind) -> Bool {
  self
  is (FunctionType
  | ConstructorType
  | MethodSignature
  | CallSignature
  | ConstructSignature
  | IndexSignature
  | GetSignature
  | SetSignature)
}

///|
fn NodeKind::is_structural_child(
  self : NodeKind,
  kind : NodeKind,
  recovered : Bool,
) -> Bool {
  if recovered && self == ErrorNode {
    return true
  }
  if kind == TupleType {
    self == TupleElement || self.is_type_child(recovered)
  } else {
    self
    is (PropertySignature
    | MethodSignature
    | CallSignature
    | ConstructSignature
    | IndexSignature
    | GetSignature
    | SetSignature)
  }
}

///|
fn Builder::structural_list(
  self : Builder,
  kind : NodeKind,
  items : IndexRange,
  span : @source.Span,
  flags : UInt32,
) -> NodeId raise AstError {
  self.check_list(items)
  let recovered = (flags & RECOVERED) != 0U
  for i in 0..<items.length() {
    if !self.kind(self.list_at(items, i)).is_structural_child(kind, recovered) {
      raise InvalidPayload
    }
  }
  self.append(
    kind,
    items.start().reinterpret_as_uint(),
    items.length().reinterpret_as_uint(),
    0U,
    span,
    flags,
  )
}

///|
/// Store tuple elements in source order, including the empty tuple.
pub fn Builder::tuple_type(
  self : Builder,
  elements : IndexRange,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.structural_list(TupleType, elements, span, flags)
}

///|
/// Retain a tuple label, an optional marker, or a rest prefix when present.
pub fn Builder::tuple_element(
  self : Builder,
  label : NodeId?,
  annotation : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  let label = if label is Some(label) {
    if self.kind(label) != Identifier {
      raise InvalidPayload
    }
    label.raw()
  } else {
    if (flags & (TUPLE_OPTIONAL | TUPLE_REST)) == 0U {
      raise InvalidPayload
    }
    NULL_NODE
  }
  if !self.kind(annotation).is_type_child((flags & RECOVERED) != 0U) {
    raise InvalidPayload
  }
  self.append(TupleElement, label, annotation.raw(), 0U, span, flags)
}

///|
/// Store an object type's property names and signatures in source order.
pub fn Builder::type_literal(
  self : Builder,
  entries : IndexRange,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.structural_list(TypeLiteral, entries, span, flags)
}

///|
fn NodeKind::is_signature_key(self : NodeKind, flags : UInt32) -> Bool {
  (flags & TYPE_MEMBER_COMPUTED) != 0U ||
  self is (Identifier | StringLiteral | NumericLiteral | BigIntLiteral) ||
  ((flags & RECOVERED) != 0U && self == ErrorNode)
}

///|
/// Append a property with optional type and initializer.
pub fn Builder::property_signature(
  self : Builder,
  key : NodeId,
  annotation : NodeId?,
  initializer : NodeId?,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if !self.kind(key).is_signature_key(flags) {
    raise InvalidPayload
  }
  let annotation = self.type_slot(annotation, flags)
  let value = if initializer is Some(value) {
    self.check_child(value)
    value.raw()
  } else {
    NULL_NODE
  }
  self.append(PropertySignature, key.raw(), annotation, value, span, flags)
}

///|
fn signature_header(
  kind : NodeKind,
  key : NodeId?,
  types : IndexRange,
  result : NodeId?,
) -> Bool {
  kind.is_type_signature() &&
  (kind is (MethodSignature | GetSignature | SetSignature)) == (key is Some(_)) &&
  (!(kind is (FunctionType | ConstructorType)) || result is Some(_)) &&
  (
    !(kind is (IndexSignature | GetSignature | SetSignature)) ||
    types.length() == 0
  )
}

///|
/// Store source-ordered parameters in shared extras with four range words.
/// The optional member key and result occupy the remaining two hot slots.
pub fn Builder::type_signature(
  self : Builder,
  kind : NodeKind,
  key : NodeId?,
  types : IndexRange,
  parameters : IndexRange,
  result : NodeId?,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if !signature_header(kind, key, types, result) {
    raise InvalidPayload
  }
  self.check_room(kind, flags, span)
  if 4 > self.max_extras - self.extras.length() {
    raise CapacityLimit
  }
  let key = if key is Some(key) {
    if !self.kind(key).is_signature_key(flags) {
      raise InvalidPayload
    }
    key.raw()
  } else {
    NULL_NODE
  }
  let result = self.type_slot(result, flags)
  self.check_list(types)
  self.check_list(parameters)
  for i in 0..<types.length() {
    if self.kind(self.list_at(types, i)) != TypeParameter {
      raise InvalidPayload
    }
  }
  for i in 0..<parameters.length() {
    if !self
      .kind(self.list_at(parameters, i))
      .is_signature_parameter((flags & RECOVERED) != 0U) {
      raise InvalidPayload
    }
  }
  let start = self.extras.length().reinterpret_as_uint()
  self.extras.push(types.start().reinterpret_as_uint())
  self.extras.push(types.length().reinterpret_as_uint())
  self.extras.push(parameters.start().reinterpret_as_uint())
  self.extras.push(parameters.length().reinterpret_as_uint())
  self.append(kind, key, start, result, span, flags)
}

///|
fn NodeKind::is_signature_parameter(self : NodeKind, recovered : Bool) -> Bool {
  self
  is (Identifier
  | TypedParameter
  | ArrayPattern
  | ObjectPattern
  | AssignmentPattern
  | RestElement) ||
  (recovered && self == ErrorNode)
}

///|
fn project_type_signature(
  kind : NodeKind,
  node : HotNode,
  extras : Array[UInt32],
) -> NodeData raise AstError {
  let start = node.p1.reinterpret_as_int()
  if start < 0 || start > extras.length() - 4 {
    raise InvalidRange
  }
  NodeData::TypeSignature(
    kind,
    optional_node(node.p0),
    payload_range(extras, extras[start], extras[start + 1]),
    payload_range(extras, extras[start + 2], extras[start + 3]),
    optional_node(node.p2),
  )
}

///|
fn Tree::validate_type_signature(
  self : Tree,
  kind : NodeKind,
  key : NodeId?,
  types : IndexRange,
  parameters : IndexRange,
  result : NodeId?,
  flags : UInt32,
) -> Unit raise AstError {
  if !signature_header(kind, key, types, result) ||
    (key is Some(key) && !self.kind(key).is_signature_key(flags)) {
    raise InvalidPayload
  }
  let recovered = (flags & RECOVERED) != 0U
  self.validate_type_slot(result, recovered)
  for i in 0..<types.length() {
    if self.kind(self.list_at(types, i)) != TypeParameter {
      raise InvalidPayload
    }
  }
  for i in 0..<parameters.length() {
    if !self.kind(self.list_at(parameters, i)).is_signature_parameter(recovered) {
      raise InvalidPayload
    }
  }
}
