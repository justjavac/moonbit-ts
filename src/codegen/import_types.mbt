///|
fn Printer::import_type(
  self : Printer,
  argument : @ast.NodeId,
  attributes : @ast.ImportAttributes,
  qualifier : @ast.NodeId?,
  arguments : @ast.IndexRange,
  flags : UInt32,
  end : Int32,
) -> Unit raise @ast.AstError {
  if (flags & @ast.TYPEOF_IMPORT_TYPE) != 0U {
    self.write(b"typeof ")
  }
  self.write(b"import(")
  self.type_node(argument)
  if attributes is (Present(entries) | LegacyAssert(entries)) {
    let comma = if self.compact { b"," } else { b", " }
    let colon = if self.compact { b":" } else { b": " }
    self.write(comma)
    self.write(if self.compact { b"{" } else { b"{ " })
    self.write(if attributes is LegacyAssert(_) { b"assert" } else { b"with" })
    self.write(colon)
    self.write(b"{")
    for i in 0..<entries.length() {
      let attribute = self.tree.list_at(entries, i)
      guard self.tree.data(attribute) is ImportTypeAttribute(key, value) else {
        raise InvalidPayload
      }
      if i > 0 {
        self.write(comma)
      } else if !self.compact {
        self.write(b" ")
      }
      self.import_name(key, false)
      self.write(colon)
      self.expression(value, 2)
    }
    if !self.compact && entries.length() > 0 {
      self.write(b" ")
    }
    self.write(if self.compact { b"}}" } else { b"} }" })
  }
  self.write(b")")
  if qualifier is Some(qualifier) {
    self.write(b".")
    self.type_node(qualifier)
  }
  if (flags & @ast.TYPE_ARGUMENTS_PRESENT) != 0U {
    self.type_arguments(arguments, end~)
  } else {
    self.comments_before(end)
  }
}
