///|
/// Store TypeScript class header roles while keeping plain JS class nodes inline.
pub fn Builder::typed_class(
  self : Builder,
  name : NodeId?,
  types : IndexRange,
  heritage : NodeId?,
  interfaces : IndexRange,
  body : NodeId,
  span : @source.Span,
  declaration~ : Bool,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  let kind = if declaration {
    NodeKind::TypedClassDeclaration
  } else {
    TypedClassExpression
  }
  self.check_room(kind, flags, span)
  let recovered = (flags & RECOVERED) != 0U
  if name is Some(name) {
    self.import_identifier(name, Binding, recovered)
  }
  if heritage is Some(heritage) {
    self.check_child(heritage)
  }
  if self.kind(body) != ClassBody {
    raise InvalidPayload
  }
  self.check_list(types)
  self.check_list(interfaces)
  for i in 0..<types.length() {
    if self.kind(self.list_at(types, i)) != TypeParameter {
      raise InvalidPayload
    }
  }
  for i in 0..<interfaces.length() {
    let kind = self.kind(self.list_at(interfaces, i))
    if kind != TypeReference && !(recovered && kind == ErrorNode) {
      raise InvalidPayload
    }
  }
  let offset = self.extras.length()
  if 5 > self.max_extras - offset {
    raise CapacityLimit
  }
  self.extras.push(heritage.map_or(NULL_NODE, id => id.raw()))
  self.extras.push(types.start().reinterpret_as_uint())
  self.extras.push(types.length().reinterpret_as_uint())
  self.extras.push(interfaces.start().reinterpret_as_uint())
  self.extras.push(interfaces.length().reinterpret_as_uint())
  self.append(
    kind,
    name.map_or(NULL_NODE, id => id.raw()),
    body.raw(),
    offset.reinterpret_as_uint(),
    span,
    flags,
  )
}

///|
fn project_typed_class(
  kind : NodeKind,
  node : HotNode,
  extras : Array[UInt32],
) -> NodeData raise AstError {
  let offset = payload_range(extras, node.p2, 5U).start()
  let name = optional_node(node.p0)
  let heritage = optional_node(extras[offset])
  let types = payload_range(extras, extras[offset + 1], extras[offset + 2])
  let interfaces = payload_range(extras, extras[offset + 3], extras[offset + 4])
  let body = NodeId(node.p1)
  if kind == TypedClassDeclaration {
    TypedClassDeclaration(name, types, heritage, interfaces, body)
  } else {
    TypedClassExpression(name, types, heritage, interfaces, body)
  }
}
