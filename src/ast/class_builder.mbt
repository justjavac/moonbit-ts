///|
/// Append a declaration with nullable name/heritage and a required ClassBody.
///
/// Three direct hot-record IDs avoid an extras record. A missing name is legal
/// for fragments/default exports; the parser checks ordinary declarations.
/// Optional children use NULL_NODE, so name/heritage NodeId zero remains valid.
pub fn Builder::class_declaration(
  self : Builder,
  name : NodeId?,
  super_class : NodeId?,
  body : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.class_record(ClassDeclaration, name, super_class, body, span, flags)
}

///|
/// Append a named or anonymous expression in the same direct-ID class layout.
///
/// Children appear in source order: optional binding, optional heritage, body.
/// Grammar permissions and necessary heritage parentheses belong to the parser
/// and printer; no source bytes or child arrays are copied by this operation.
pub fn Builder::class_expression(
  self : Builder,
  name : NodeId?,
  super_class : NodeId?,
  body : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.class_record(ClassExpression, name, super_class, body, span, flags)
}

///|
fn Builder::class_record(
  self : Builder,
  kind : NodeKind,
  name : NodeId?,
  super_class : NodeId?,
  body : NodeId,
  span : @source.Span,
  flags : UInt32,
) -> NodeId raise AstError {
  self.check_room(kind, flags, span)
  if name is Some(name) {
    self.check_child(name)
    if !(self.kind(name) is (Identifier | ErrorNode)) {
      raise InvalidPayload
    }
  }
  if super_class is Some(super_class) {
    self.check_child(super_class)
  }
  self.check_child(body)
  if self.kind(body) != ClassBody {
    raise InvalidPayload
  }
  self.append(
    kind,
    name.map(NodeId::raw).unwrap_or(NULL_NODE),
    super_class.map(NodeId::raw).unwrap_or(NULL_NODE),
    body.raw(),
    span,
    flags,
  )
}

///|
/// Append a source-ordered class member range in the shared extras table.
///
/// Public, private and computed fields and methods share this member range.
/// Unsupported members are ErrorNodes and require RECOVERED. Range, child and
/// flag errors mutate no buffers; fields keep their own direct hot payload.
pub fn Builder::class_body(
  self : Builder,
  members : IndexRange,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(ClassBody, flags, span)
  self.check_list(members)
  for index in 0..<members.length() {
    let kind = self.kind(self.list_at(members, index))
    if !(kind
      is (PropertyDefinition
      | TypedPropertyDefinition
      | MethodDefinition
      | TypedMethodDefinition
      | StaticBlock
      | IndexSignature)) &&
      !(kind == ErrorNode && (flags & RECOVERED) != 0U) {
      raise InvalidPayload
    }
  }
  self.append(
    ClassBody,
    members.start().reinterpret_as_uint(),
    members.length().reinterpret_as_uint(),
    0U,
    span,
    flags,
  )
}

///|
/// Append a field with a required key and nullable AssignmentExpression value.
///
/// The hot record stores key/value IDs and two bits: computed and static.
/// Noncomputed keys are IdentifierName, PrivateIdentifier or string/number/
/// BigInt literals. Missing keys need RECOVERED. NULL_NODE represents absence,
/// preserving initializer NodeId zero, and no per-field extras are allocated.
/// Source-context early errors belong to the parser. Invalid inputs do not
/// append nodes or payload words.
pub fn Builder::property_definition(
  self : Builder,
  key : NodeId,
  value : NodeId?,
  span : @source.Span,
  computed~ : Bool = false,
  is_static~ : Bool = false,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(PropertyDefinition, flags, span)
  self.check_child(key)
  let kind = self.kind(key)
  if !computed &&
    !(kind
    is (Identifier
    | PrivateIdentifier
    | StringLiteral
    | NumericLiteral
    | BigIntLiteral)) &&
    !(kind == ErrorNode && (flags & RECOVERED) != 0U) {
    raise InvalidPayload
  }
  if value is Some(value) {
    self.check_child(value)
  }
  self.append(
    PropertyDefinition,
    key.raw(),
    value.map(NodeId::raw).unwrap_or(NULL_NODE),
    (if computed { 1U } else { 0U }) | (if is_static { 2U } else { 0U }),
    span,
    flags,
  )
}
