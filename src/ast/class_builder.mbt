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
/// The current grammar accepts empty bodies. Unsupported members are retained
/// as ErrorNodes and require RECOVERED; class fields/methods/static blocks are
/// added in later schema revisions. Range/child/flag errors mutate no buffers.
pub fn Builder::class_body(
  self : Builder,
  members : IndexRange,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(ClassBody, flags, span)
  self.check_list(members)
  for index in 0..<members.length() {
    if self.kind(self.list_at(members, index)) != ErrorNode ||
      (flags & RECOVERED) == 0U {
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
