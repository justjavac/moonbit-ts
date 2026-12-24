///|
/// Append one validated child and two scalar metadata words.
fn Builder::one_child(
  self : Builder,
  kind : NodeKind,
  child : NodeId,
  span : @source.Span,
  p1 : UInt32,
  p2 : UInt32,
  flags : UInt32,
) -> NodeId raise AstError {
  self.check_room(kind, flags, span)
  self.check_child(child)
  self.append(kind, child.raw(), p1, p2, span, flags)
}

///|
/// Append two validated children and one scalar metadata word.
fn Builder::two_children(
  self : Builder,
  kind : NodeKind,
  left : NodeId,
  right : NodeId,
  span : @source.Span,
  metadata : UInt32,
  flags : UInt32,
) -> NodeId raise AstError {
  self.check_room(kind, flags, span)
  self.check_child(left)
  self.check_child(right)
  self.append(kind, left.raw(), right.raw(), metadata, span, flags)
}

///|
/// Append a validated shared list without copying its children.
fn Builder::list_record(
  self : Builder,
  kind : NodeKind,
  children : IndexRange,
  span : @source.Span,
  flags : UInt32,
) -> NodeId raise AstError {
  self.check_room(kind, flags, span)
  self.check_list(children)
  self.append(
    kind,
    children.start().reinterpret_as_uint(),
    children.length().reinterpret_as_uint(),
    0U,
    span,
    flags,
  )
}

///|
/// Append a Boolean value; synthetic values may use an empty source span.
pub fn Builder::boolean_literal(
  self : Builder,
  value : Bool,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if span.start == span.end && (flags & SYNTHETIC) == 0U {
    raise InvalidSpan(span)
  }
  self.append(BooleanLiteral, if value { 1U } else { 0U }, 0U, 0U, span, flags)
}

///|
/// Append null without allocating literal text.
pub fn Builder::null_literal(
  self : Builder,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if span.start == span.end && (flags & SYNTHETIC) == 0U {
    raise InvalidSpan(span)
  }
  self.append(NullLiteral, 0U, 0U, 0U, span, flags)
}

///|
/// Append raw BigInt source without converting its numeric value.
pub fn Builder::bigint_literal(
  self : Builder,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if span.start == span.end {
    raise InvalidSpan(span)
  }
  self.append(
    BigIntLiteral,
    span.start.reinterpret_as_uint(),
    span.end.reinterpret_as_uint(),
    0U,
    span,
    flags,
  )
}

///|
/// Append raw regexp body coordinates and the independent eight-bit flag mask.
pub fn Builder::regexp_literal(
  self : Builder,
  pattern : @source.Span,
  mask : UInt32,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(RegExpLiteral, flags, span)
  if self.source.slice(pattern) is None ||
    pattern.start < span.start ||
    pattern.end > span.end {
    raise InvalidSpan(pattern)
  }
  if mask > 255U {
    raise InvalidPayload
  }
  self.append(
    RegExpLiteral,
    pattern.start.reinterpret_as_uint(),
    pattern.end.reinterpret_as_uint(),
    mask,
    span,
    flags,
  )
}

///|
/// Append this; grammar context checks belong to the parser.
pub fn Builder::this_expression(
  self : Builder,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.append(ThisExpression, 0U, 0U, 0U, span, flags)
}

///|
/// Append super for a property or call production.
pub fn Builder::super_expression(
  self : Builder,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.append(SuperExpression, 0U, 0U, 0U, span, flags)
}

///|
/// Append a prefix unary node, checking the registered operator position.
pub fn Builder::unary(
  self : Builder,
  argument : NodeId,
  operator : Operator,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if operator.position() != Unary {
    raise InvalidPayload
  }
  self.one_child(UnaryExpression, argument, span, operator.id(), 0U, flags)
}

///|
/// Append a prefix or postfix update without conflating it with unary +/-.
pub fn Builder::update(
  self : Builder,
  argument : NodeId,
  operator : Operator,
  span : @source.Span,
  prefix~ : Bool = true,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if operator.position() != Update {
    raise InvalidPayload
  }
  self.one_child(
    UpdateExpression,
    argument,
    span,
    operator.id(),
    if prefix {
      1U
    } else {
      0U
    },
    flags,
  )
}

///|
/// Append a short-circuit logical node with a logical-only operator.
pub fn Builder::logical(
  self : Builder,
  left : NodeId,
  right : NodeId,
  operator : Operator,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if operator.position() != Logical {
    raise InvalidPayload
  }
  self.two_children(LogicalExpression, left, right, span, operator.id(), flags)
}

///|
/// Append three conditional children in source order.
pub fn Builder::conditional(
  self : Builder,
  condition : NodeId,
  consequent : NodeId,
  alternate : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(ConditionalExpression, flags, span)
  self.check_child(condition)
  self.check_child(consequent)
  self.check_child(alternate)
  self.append(
    ConditionalExpression,
    condition.raw(),
    consequent.raw(),
    alternate.raw(),
    span,
    flags,
  )
}

///|
/// Append a sequence containing at least two expressions.
pub fn Builder::sequence(
  self : Builder,
  expressions : IndexRange,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if expressions.length() < 2 {
    raise InvalidPayload
  }
  self.list_record(SequenceExpression, expressions, span, flags)
}

///|
/// Append a member link with computed/optional bits independent of node flags.
pub fn Builder::member_access(
  self : Builder,
  object_node : NodeId,
  property : NodeId,
  span : @source.Span,
  computed~ : Bool = false,
  optional~ : Bool = false,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_child(property)
  if !computed {
    let kind = self.hot[property.raw().reinterpret_as_int()].kind_flags &
      0xffffU
    if kind != NodeKind::Identifier.id() &&
      kind != NodeKind::PrivateIdentifier.id() &&
      !(kind == NodeKind::ErrorNode.id() && (flags & RECOVERED) != 0U) {
      raise InvalidPayload
    }
  }
  let bits = (if computed { 1U } else { 0U }) | (if optional { 2U } else { 0U })
  self.two_children(MemberExpression, object_node, property, span, bits, flags)
}

///|
/// Append new, preserving whether parentheses occur in its production.
pub fn Builder::new_expression(
  self : Builder,
  callee : NodeId,
  arguments : IndexRange,
  span : @source.Span,
  has_arguments~ : Bool = true,
  types? : IndexRange,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  let flags = flags | (if has_arguments { NEW_WITH_ARGUMENTS } else { 0U })
  if (flags & NEW_WITH_ARGUMENTS) == 0U && arguments.length() != 0 {
    raise InvalidPayload
  }
  self.invocation(NewExpression, callee, arguments, types, span, flags)
}

///|
fn Builder::invocation(
  self : Builder,
  kind : NodeKind,
  callee : NodeId,
  arguments : IndexRange,
  types : IndexRange?,
  span : @source.Span,
  flags : UInt32,
) -> NodeId raise AstError {
  if (flags & TYPE_ARGUMENTS_PRESENT) != 0U {
    raise InvalidPayload
  }
  let flags = flags |
    (if types is Some(_) { TYPE_ARGUMENTS_PRESENT } else { 0U })
  self.check_room(kind, flags, span)
  self.check_child(callee)
  self.check_list(arguments)
  let payload = match types {
    Some(types) => self.invocation_types(types, arguments.length(), flags)
    None => arguments.length().reinterpret_as_uint()
  }
  self.append(
    kind,
    callee.raw(),
    arguments.start().reinterpret_as_uint(),
    payload,
    span,
    flags,
  )
}

///|
/// Wrap the continuous optional-chain extent explicitly.
pub fn Builder::chain(
  self : Builder,
  expression : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.one_child(ChainExpression, expression, span, 0U, 0U, flags)
}

///|
/// Append array elements; elisions are explicit ArrayHole children.
pub fn Builder::array_expression(
  self : Builder,
  elements : IndexRange,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.list_record(ArrayExpression, elements, span, flags)
}

///|
/// Append an explicit elision, retaining a valid zero-width source location.
pub fn Builder::array_hole(
  self : Builder,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.append(ArrayHole, 0U, 0U, 0U, span, flags | SYNTHETIC)
}

///|
/// Append an object property list without copying it.
pub fn Builder::object_expression(
  self : Builder,
  properties : IndexRange,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.list_record(ObjectExpression, properties, span, flags)
}

///|
/// Append a property form and independent method/shorthand/computed facts.
pub fn Builder::property(
  self : Builder,
  key : NodeId,
  value : NodeId,
  span : @source.Span,
  kind~ : PropertyKind = Init,
  is_method~ : Bool = false,
  shorthand~ : Bool = false,
  computed~ : Bool = false,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  let bits = kind.id() |
    (if is_method { 4U } else { 0U }) |
    (if shorthand { 8U } else { 0U }) |
    (if computed { 16U } else { 0U })
  self.two_children(ObjectProperty, key, value, span, bits, flags)
}

///|
/// Append a spread argument; parent grammar determines the allowed position.
pub fn Builder::spread(
  self : Builder,
  argument : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.one_child(SpreadElement, argument, span, 0U, 0U, flags)
}

///|
/// Append source-local template content and checked role/value markers.
pub fn Builder::template_element(
  self : Builder,
  raw : @source.Span,
  role : TemplateRole,
  span : @source.Span,
  invalid_escape~ : Bool = false,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(TemplateElement, flags, span)
  if self.source.slice(raw) is None ||
    raw.start < span.start ||
    raw.end > span.end {
    raise InvalidSpan(raw)
  }
  let bits = role.id() | (if invalid_escape { 4U } else { 0U })
  self.append(
    TemplateElement,
    raw.start.reinterpret_as_uint(),
    raw.end.reinterpret_as_uint(),
    bits,
    span,
    flags,
  )
}

///|
/// Append four template range words only after all roles and budgets pass.
pub fn Builder::template_literal(
  self : Builder,
  quasis : IndexRange,
  expressions : IndexRange,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.template_record(TemplateLiteral, quasis, expressions, span, flags)
}

///|
/// Store type substitutions and raw template quasis in alternating source order.
pub fn Builder::template_literal_type(
  self : Builder,
  quasis : IndexRange,
  types : IndexRange,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_list(types)
  let recovered = (flags & RECOVERED) != 0U
  for i in 0..<types.length() {
    if !self.kind(self.list_at(types, i)).is_type_child(recovered) {
      raise InvalidPayload
    }
  }
  self.template_record(TemplateLiteralType, quasis, types, span, flags)
}

///|
fn Builder::template_record(
  self : Builder,
  kind : NodeKind,
  quasis : IndexRange,
  substitutions : IndexRange,
  span : @source.Span,
  flags : UInt32,
) -> NodeId raise AstError {
  self.check_room(kind, flags, span)
  self.check_list(quasis)
  self.check_list(substitutions)
  if quasis.length() != substitutions.length() + 1 {
    raise InvalidPayload
  }
  if 4 > self.max_extras - self.extras.length() {
    raise CapacityLimit
  }
  for index in 0..<quasis.length() {
    let raw = self.extras[quasis.start() + index]
    let record = self.hot[raw.reinterpret_as_int()]
    let expected : TemplateRole = if substitutions.length() == 0 {
      NoSubstitution
    } else if index == 0 {
      Head
    } else if index + 1 == quasis.length() {
      Tail
    } else {
      Middle
    }
    if (record.kind_flags & 0xffffU) != NodeKind::TemplateElement.id() ||
      (record.p2 & 3U) != expected.id() {
      raise InvalidPayload
    }
  }
  let first = self.extras.length().reinterpret_as_uint()
  self.extras.push(quasis.start().reinterpret_as_uint())
  self.extras.push(quasis.length().reinterpret_as_uint())
  self.extras.push(substitutions.start().reinterpret_as_uint())
  self.extras.push(substitutions.length().reinterpret_as_uint())
  self.append(kind, first, 0U, 0U, span, flags)
}

///|
/// Append a tag and a template literal without decoding any quasi.
pub fn Builder::tagged_template(
  self : Builder,
  tag : NodeId,
  quasi : NodeId,
  span : @source.Span,
  types? : IndexRange,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_child(quasi)
  if (self.hot[quasi.raw().reinterpret_as_int()].kind_flags & 0xffffU) !=
    NodeKind::TemplateLiteral.id() {
    raise InvalidPayload
  }
  if (flags & TYPE_ARGUMENTS_PRESENT) != 0U {
    raise InvalidPayload
  }
  if types is Some(types) {
    let flags = flags | TYPE_ARGUMENTS_PRESENT
    self.check_room(TaggedTemplateExpression, flags, span)
    self.check_child(tag)
    let payload = self.invocation_types(types, 0, flags)
    self.append(
      TaggedTemplateExpression,
      tag.raw(),
      quasi.raw(),
      payload,
      span,
      flags,
    )
  } else {
    self.two_children(TaggedTemplateExpression, tag, quasi, span, 0U, flags)
  }
}

///|
/// Append dynamic import with nullable options and a scalar phase in the hot record.
///
/// The parser enforces argument counts for each enabled grammar version; this
/// constructor validates structural child IDs and keeps Evaluate as default.
pub fn Builder::import_expression(
  self : Builder,
  source : NodeId,
  options : NodeId?,
  span : @source.Span,
  phase~ : ImportPhase = Evaluate,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(ImportExpression, flags, span)
  self.check_child(source)
  if options is Some(value) {
    self.check_child(value)
  }
  self.append(
    ImportExpression,
    source.raw(),
    match options {
      Some(value) => value.raw()
      None => NULL_NODE
    },
    phase.id(),
    span,
    flags,
  )
}

///|
/// Append two IdentifierName children for a meta property.
pub fn Builder::meta_property(
  self : Builder,
  meta : NodeId,
  property : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_child(meta)
  self.check_child(property)
  if (self.hot[meta.raw().reinterpret_as_int()].kind_flags & 0xffffU) !=
    NodeKind::Identifier.id() ||
    (self.hot[property.raw().reinterpret_as_int()].kind_flags & 0xffffU) !=
    NodeKind::Identifier.id() {
    raise InvalidPayload
  }
  self.two_children(MetaProperty, meta, property, span, 0U, flags)
}

///|
/// Append a nonempty private spelling including its source # prefix.
pub fn Builder::private_identifier(
  self : Builder,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  if span.start == span.end {
    raise InvalidSpan(span)
  }
  self.append(
    PrivateIdentifier,
    span.start.reinterpret_as_uint(),
    span.end.reinterpret_as_uint(),
    0U,
    span,
    flags,
  )
}
