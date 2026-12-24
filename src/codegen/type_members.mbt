///|
fn Printer::type_literal(
  self : Printer,
  entries : @ast.IndexRange,
  end : Int32,
) -> Unit raise @ast.AstError {
  self.write(b"{")
  self.type_member_list(entries)
  if !self.compact && entries.length() > 0 {
    self.write(b" ")
  }
  self.comments_before(end)
  self.write(b"}")
}

///|
fn Printer::type_member_list(
  self : Printer,
  entries : @ast.IndexRange,
) -> Unit raise @ast.AstError {
  for i in 0..<entries.length() {
    if !self.compact {
      self.write(b" ")
    }
    self.type_node(self.tree.list_at(entries, i))
    self.write(b";")
  }
}

///|
fn Printer::mapped_modifier(
  self : Printer,
  modifier : @ast.MappedModifier,
  marker : Bytes,
) -> Unit raise @ast.AstError {
  match modifier {
    Absent => return
    Bare => ()
    Add => self.write(b"+")
    Remove => self.write(b"-")
  }
  self.write(marker)
}

///|
fn Printer::mapped_type(
  self : Printer,
  parameter : @ast.NodeId,
  name_type : @ast.NodeId?,
  value_type : @ast.NodeId?,
  members : @ast.IndexRange,
  readonly_modifier : @ast.MappedModifier,
  optional : @ast.MappedModifier,
  end : Int32,
) -> Unit raise @ast.AstError {
  guard self.tree.data(parameter) is TypeParameter(name, Some(key), None) else {
    raise InvalidPayload
  }
  self.write(if self.compact { b"{" } else { b"{ " })
  self.mapped_modifier(readonly_modifier, b"readonly ")
  self.write(b"[")
  self.type_node(name)
  self.write(b" in ")
  self.type_node(key)
  if name_type is Some(name_type) {
    self.write(b" as ")
    self.type_node(name_type)
  }
  self.write(b"]")
  self.mapped_modifier(optional, b"?")
  if value_type is Some(value_type) {
    self.write(if self.compact { b":" } else { b": " })
    self.type_node(value_type)
  }
  if members.length() > 0 {
    self.write(b";")
    self.type_member_list(members)
  }
  if !self.compact {
    self.write(b" ")
  }
  self.comments_before(end)
  self.write(b"}")
}

///|
fn Printer::type_member_prefix(
  self : Printer,
  flags : UInt32,
) -> Unit raise @ast.AstError {
  if (flags & @ast.TYPE_MEMBER_READONLY) != 0U {
    self.write(b"readonly ")
  }
}

///|
fn Printer::type_member_name(
  self : Printer,
  key : @ast.NodeId,
  flags : UInt32,
) -> Unit raise @ast.AstError {
  let computed = (flags & @ast.TYPE_MEMBER_COMPUTED) != 0U
  if computed {
    self.write(b"[")
  }
  self.expression(key, 2)
  if computed {
    self.write(b"]")
  }
  if (flags & @ast.TYPE_MEMBER_OPTIONAL) != 0U {
    self.write(b"?")
  }
}

///|
fn Printer::type_signature(
  self : Printer,
  id : @ast.NodeId,
  kind : @ast.NodeKind,
  key : @ast.NodeId?,
  types : @ast.IndexRange,
  parameters : @ast.IndexRange,
  result : @ast.NodeId?,
) -> Unit raise @ast.AstError {
  let flags = self.tree.flags(id)
  if kind is (ConstructorType | ConstructSignature) {
    if (flags & @ast.ABSTRACT_CONSTRUCTOR) != 0U {
      self.write(b"abstract ")
    }
    self.write(b"new ")
  } else if kind == GetSignature {
    self.write(b"get ")
  } else if kind == SetSignature {
    self.write(b"set ")
  } else {
    self.type_member_prefix(flags)
  }
  if key is Some(key) {
    self.type_member_name(key, flags)
  }
  self.type_parameters(types)
  let boundary = if result is Some(result) {
    self.tree.span(result).start
  } else {
    self.tree.span(id).end
  }
  self.parameters(parameters, boundary, brackets=kind == IndexSignature)
  if result is Some(result) {
    if kind is (FunctionType | ConstructorType) {
      self.write(if self.compact { b"=>" } else { b" => " })
    } else {
      self.write(if self.compact { b":" } else { b": " })
    }
    self.type_node(result)
  }
}
