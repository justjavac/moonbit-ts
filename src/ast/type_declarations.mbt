///|
/// Store an alias's name, type parameters and right-hand type in source order.
pub fn Builder::type_alias_declaration(
  self : Builder,
  name : NodeId,
  types : IndexRange,
  value : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.type_declaration(
    TypeAliasDeclaration,
    name,
    types,
    None,
    value,
    span,
    flags,
  )
}

///|
/// Store an interface's name, type parameters, bases and braced member list.
pub fn Builder::interface_declaration(
  self : Builder,
  name : NodeId,
  types : IndexRange,
  bases : IndexRange,
  body : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.type_declaration(
    InterfaceDeclaration,
    name,
    types,
    Some(bases),
    body,
    span,
    flags,
  )
}

///|
fn valid_interface_part(kind : NodeKind, body : Bool, recovered : Bool) -> Bool {
  (recovered && kind == ErrorNode) ||
  kind == (if body { TypeLiteral } else { TypeReference })
}

///|
/// Keep the name and value/body inline, with list ranges in shared extras.
fn Builder::type_declaration(
  self : Builder,
  kind : NodeKind,
  name : NodeId,
  types : IndexRange,
  bases : IndexRange?,
  tail : NodeId,
  span : @source.Span,
  flags : UInt32,
) -> NodeId raise AstError {
  self.check_room(kind, flags, span)
  let recovered = (flags & RECOVERED) != 0U
  self.import_identifier(name, Binding, recovered)
  self.check_list(types)
  for i in 0..<types.length() {
    if self.kind(self.list_at(types, i)) != TypeParameter {
      raise InvalidPayload
    }
  }
  let tail_kind = self.kind(tail)
  let words = if bases is Some(_) { 4 } else { 2 }
  let offset = self.extras.length()
  if words > self.max_extras - offset {
    raise CapacityLimit
  }
  if bases is Some(bases) {
    if !valid_interface_part(tail_kind, true, recovered) {
      raise InvalidPayload
    }
    self.check_list(bases)
    for i in 0..<bases.length() {
      if !valid_interface_part(
          self.kind(self.list_at(bases, i)),
          false,
          recovered,
        ) {
        raise InvalidPayload
      }
    }
  } else if !tail_kind.is_type_child(recovered) {
    raise InvalidPayload
  }
  self.extras.push(types.start().reinterpret_as_uint())
  self.extras.push(types.length().reinterpret_as_uint())
  if bases is Some(bases) {
    self.extras.push(bases.start().reinterpret_as_uint())
    self.extras.push(bases.length().reinterpret_as_uint())
  }
  self.append(
    kind,
    name.raw(),
    tail.raw(),
    offset.reinterpret_as_uint(),
    span,
    flags,
  )
}

///|
fn project_type_declaration(
  kind : NodeKind,
  node : HotNode,
  extras : Array[UInt32],
) -> NodeData raise AstError {
  let interface = kind == InterfaceDeclaration
  let offset = payload_range(extras, node.p2, if interface { 4U } else { 2U }).start()
  let types = payload_range(extras, extras[offset], extras[offset + 1])
  let name = NodeId(node.p0)
  let tail = NodeId(node.p1)
  if interface {
    let bases = payload_range(extras, extras[offset + 2], extras[offset + 3])
    InterfaceDeclaration(name, types, bases, tail)
  } else {
    TypeAliasDeclaration(name, types, tail)
  }
}

///|
fn Tree::validate_type_declaration(
  self : Tree,
  id : NodeId,
) -> Unit raise AstError {
  let recovered = (self.flags(id) & RECOVERED) != 0U
  let (name, types) = match self.data(id) {
    TypeAliasDeclaration(name, types, value) => {
      if !self.kind(value).is_type_child(recovered) {
        raise InvalidPayload
      }
      (name, types)
    }
    InterfaceDeclaration(name, types, bases, body) => {
      if !valid_interface_part(self.kind(body), true, recovered) {
        raise InvalidPayload
      }
      for i in 0..<bases.length() {
        if !valid_interface_part(
            self.kind(self.list_at(bases, i)),
            false,
            recovered,
          ) {
          raise InvalidPayload
        }
      }
      (name, types)
    }
    _ => raise InvalidPayload
  }
  self.import_identifier(name, Binding, recovered)
  for i in 0..<types.length() {
    if self.kind(self.list_at(types, i)) != TypeParameter {
      raise InvalidPayload
    }
  }
}
