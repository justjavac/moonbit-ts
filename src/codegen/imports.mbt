///|
/// Print a checked binding/name child, retaining its source spelling and comments.
fn Printer::import_name(
  self : Printer,
  id : @ast.NodeId,
  binding : Bool,
) -> Unit raise @ast.AstError {
  if (self.tree.flags(id) & @ast.RECOVERED) != 0U {
    raise InvalidPayload
  }
  let kind = self.tree.kind(id)
  if kind == Identifier {
    if self.tree.identifier_role(id) != (if binding { Binding } else { Name }) {
      raise InvalidPayload
    }
  } else if binding || kind != StringLiteral {
    raise InvalidPayload
  }
  self.expression(id, 0)
}

///|
/// Print one direct specifier, never manufacturing a child or decoding a String.
fn Printer::import_specifier(
  self : Printer,
  id : @ast.NodeId,
) -> Unit raise @ast.AstError {
  self.enter()
  if (self.tree.flags(id) & @ast.RECOVERED) != 0U {
    raise InvalidPayload
  }
  self.comments_before(self.tree.span(id).start)
  match self.tree.data(id) {
    ImportDefaultSpecifier(binding) => self.import_name(binding, true)
    ImportNamespaceSpecifier(binding) => {
      self.write(b"* as ")
      self.import_name(binding, true)
    }
    ImportSpecifier(imported, binding) => {
      self.import_name(imported, false)
      if self.tree.kind(imported) != Identifier ||
        self.tree.span(imported) != self.tree.span(binding) {
        self.write(b" as ")
        self.import_name(binding, true)
      } else if self.tree.kind(binding) != Identifier ||
        self.tree.identifier_role(binding) != Binding {
        raise InvalidPayload
      }
    }
    _ => raise InvalidPayload
  }
  self.depth -= 1
}

///|
/// Print static imports and standard with attributes in source-order comment traversal.
fn Printer::import_declaration(
  self : Printer,
  id : @ast.NodeId,
) -> Unit raise @ast.AstError {
  guard self.tree.data(id) is ImportDeclaration(specifiers, source, attributes) else {
    raise InvalidPayload
  }
  if self.tree.kind(source) != StringLiteral {
    raise InvalidPayload
  }
  self.write(b"import ")
  let mut first = 0
  if specifiers.length() > 0 {
    let head = self.tree.list_at(specifiers, 0)
    if self.tree.kind(head) == ImportDefaultSpecifier {
      self.import_specifier(head)
      first = 1
      if first < specifiers.length() {
        self.write(if self.compact { b"," } else { b", " })
      }
    }
    if first < specifiers.length() &&
      self.tree.kind(self.tree.list_at(specifiers, first)) ==
      ImportNamespaceSpecifier {
      if first + 1 != specifiers.length() {
        raise InvalidPayload
      }
      self.import_specifier(self.tree.list_at(specifiers, first))
    } else if first < specifiers.length() {
      self.write(if self.compact { b"{" } else { b"{ " })
      for index in first..<specifiers.length() {
        let specifier = self.tree.list_at(specifiers, index)
        if self.tree.kind(specifier) != ImportSpecifier {
          raise InvalidPayload
        }
        if index > first {
          self.write(if self.compact { b"," } else { b", " })
        }
        self.import_specifier(specifier)
      }
      self.write(if self.compact { b"}" } else { b" }" })
    }
    self.comments_before(self.tree.span(source).start)
    self.write(b" from ")
  }
  self.expression(source, 0)
  if attributes is Present(entries) {
    let offset = if entries.length() > 0 {
      self.tree.span(self.tree.list_at(entries, 0)).start
    } else {
      self.tree.span(id).end
    }
    self.comments_before(offset)
    self.write(if self.compact { b" with{" } else { b" with {" })
    if entries.length() > 0 && !self.compact {
      self.write(b" ")
    }
    for index in 0..<entries.length() {
      let attribute = self.tree.list_at(entries, index)
      if (self.tree.flags(attribute) & @ast.RECOVERED) != 0U {
        raise InvalidPayload
      }
      guard self.tree.data(attribute) is ImportAttribute(key, value) else {
        raise InvalidPayload
      }
      if self.tree.kind(value) != StringLiteral {
        raise InvalidPayload
      }
      if index > 0 {
        self.write(if self.compact { b"," } else { b", " })
      }
      self.import_name(key, false)
      self.write(if self.compact { b":" } else { b": " })
      self.expression(value, 0)
    }
    self.comments_before(self.tree.span(id).end)
    if entries.length() > 0 && !self.compact {
      self.write(b" ")
    }
    self.write(b"}")
  }
  self.comments_before(self.tree.span(id).end)
  self.write(b";")
}
