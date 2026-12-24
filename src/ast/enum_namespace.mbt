///|
/// The source spelling of a namespace or ambient module declaration.
#derive(Debug, Eq)
pub(all) enum NamespaceForm {
  NamespaceKeyword
  ModuleKeyword
  GlobalAugmentation
  DottedSegment
}

///|
fn NamespaceForm::id(self : NamespaceForm) -> UInt32 {
  match self {
    NamespaceKeyword => 0U
    ModuleKeyword => 1U
    GlobalAugmentation => 2U
    DottedSegment => 3U
  }
}

///|
fn namespace_form(raw : UInt32) -> NamespaceForm raise AstError {
  match raw {
    0U => NamespaceKeyword
    1U => ModuleKeyword
    2U => GlobalAugmentation
    3U => DottedSegment
    _ => raise InvalidPayload
  }
}

///|
/// Store an enum declaration with a binding and source-ordered members.
pub fn Builder::enum_declaration(
  self : Builder,
  name : NodeId,
  members : IndexRange,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(EnumDeclaration, flags, span)
  self.import_identifier(name, Binding, (flags & RECOVERED) != 0U)
  self.check_list(members)
  for i in 0..<members.length() {
    if self.kind(self.list_at(members, i)) != EnumMember {
      raise InvalidPayload
    }
  }
  self.append(
    EnumDeclaration,
    name.raw(),
    members.start().reinterpret_as_uint(),
    members.length().reinterpret_as_uint(),
    span,
    flags,
  )
}

///|
/// Store the spelling or computed key and optional initializer of an enum member.
pub fn Builder::enum_member(
  self : Builder,
  name : NodeId,
  value : NodeId?,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  let kind = self.kind(name)
  if (flags & COMPUTED_ENUM_MEMBER) == 0U &&
    !(kind is (NumericLiteral | BigIntLiteral)) {
    self.import_name(name, (flags & RECOVERED) != 0U)
  }
  if value is Some(value) {
    self.check_child(value)
  }
  self.append(
    EnumMember,
    name.raw(),
    value.map_or(NULL_NODE, id => id.raw()),
    0U,
    span,
    flags,
  )
}

///|
fn valid_namespace_body(
  form : NamespaceForm,
  name : NodeKind,
  body : NodeData?,
) -> Bool {
  match body {
    Some(NamespaceBody(_)) => true
    Some(NamespaceDeclaration(DottedSegment, _, _)) =>
      name != StringLiteral && form != GlobalAugmentation
    Some(ErrorNode) => false
    None => form == ModuleKeyword && name == StringLiteral
    _ => false
  }
}

///|
/// Store a namespace segment, a quoted module name or the global augmentation name,
/// followed by the next dotted segment or a braced body. A quoted ambient
/// module can omit its body.
pub fn Builder::namespace_declaration(
  self : Builder,
  form : NamespaceForm,
  name : NodeId,
  body : NodeId?,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  let recovered = (flags & RECOVERED) != 0U
  let name_kind = self.kind(name)
  if form != ModuleKeyword || name_kind != StringLiteral {
    let role = if form is (DottedSegment | GlobalAugmentation) {
      Name
    } else {
      Binding
    }
    self.import_identifier(name, role, recovered)
  }
  let body_data = if body is Some(id) { Some(self.data(id)) } else { None }
  if !valid_namespace_body(form, name_kind, body_data) &&
    !(recovered && body_data is (None | Some(ErrorNode))) {
    raise InvalidPayload
  }
  self.append(
    NamespaceDeclaration,
    name.raw(),
    body.map_or(NULL_NODE, id => id.raw()),
    form.id(),
    span,
    flags,
  )
}

///|
/// Store a braced namespace's statement list without introducing a JavaScript block.
pub fn Builder::namespace_body(
  self : Builder,
  items : IndexRange,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_list(items)
  for i in 0..<items.length() {
    if !self.kind(self.list_at(items, i)).is_statement_list_item() {
      raise InvalidPayload
    }
  }
  self.list_record(NamespaceBody, items, span, flags)
}

///|
fn Tree::validate_enum_namespace(
  self : Tree,
  id : NodeId,
  record : HotNode,
) -> Unit raise AstError {
  let flags = self.flags(id)
  let recovered = (flags & RECOVERED) != 0U
  match self.data(id) {
    EnumDeclaration(name, members) => {
      self.import_identifier(name, Binding, recovered)
      for i in 0..<members.length() {
        if self.kind(self.list_at(members, i)) != EnumMember {
          raise InvalidPayload
        }
      }
    }
    EnumMember(name, _) => {
      let kind = self.kind(name)
      if record.p2 != 0U {
        raise InvalidPayload
      }
      if (flags & COMPUTED_ENUM_MEMBER) == 0U &&
        !(kind is (NumericLiteral | BigIntLiteral)) {
        self.import_name(name, recovered)
      }
    }
    NamespaceDeclaration(form, name, body) => {
      let name_kind = self.kind(name)
      if form != ModuleKeyword || name_kind != StringLiteral {
        let role = if form is (DottedSegment | GlobalAugmentation) {
          Name
        } else {
          Binding
        }
        self.import_identifier(name, role, recovered)
      }
      let body_data = if body is Some(id) { Some(self.data(id)) } else { None }
      if !valid_namespace_body(form, name_kind, body_data) &&
        !(recovered && body_data is (None | Some(ErrorNode))) {
        raise InvalidPayload
      }
    }
    NamespaceBody(items) => {
      if record.p2 != 0U {
        raise InvalidPayload
      }
      for i in 0..<items.length() {
        if !self.kind(self.list_at(items, i)).is_statement_list_item() {
          raise InvalidPayload
        }
      }
    }
    _ => raise InvalidPayload
  }
}
