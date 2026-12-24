///|
/// Print an enum declaration with source-backed names and initializers.
fn Printer::enum_declaration(
  self : Printer,
  id : @ast.NodeId,
  name : @ast.NodeId,
  members : @ast.IndexRange,
) -> Unit raise @ast.AstError {
  if !self.typescript {
    raise InvalidPayload
  }
  if (self.tree.flags(id) & @ast.CONST_ENUM) != 0U {
    self.write(b"const ")
  }
  self.write(b"enum ")
  self.expression(name, 0)
  self.write(if self.compact { b"{" } else { b" {" })
  if !self.compact {
    self.newline()
  }
  self.indent_level += 1
  for i in 0..<members.length() {
    let entry = self.tree.list_at(members, i)
    if (self.tree.flags(entry) & @ast.RECOVERED) != 0U {
      raise InvalidPayload
    }
    guard self.tree.data(entry) is EnumMember(key, value) else {
      raise InvalidPayload
    }
    self.comments_before(self.tree.span(entry).start)
    self.indent()
    let computed = (self.tree.flags(entry) & @ast.COMPUTED_ENUM_MEMBER) != 0U
    if computed {
      self.write(b"[")
    }
    self.expression(key, if computed { 2 } else { 0 })
    if computed {
      self.write(b"]")
    }
    if value is Some(value) {
      self.write(if self.compact { b"=" } else { b" = " })
      self.expression(value, 2)
    }
    if i + 1 < members.length() {
      self.write(b",")
    }
    if !self.compact {
      self.newline()
    }
  }
  self.comments_before(self.tree.span(id).end)
  self.indent_level -= 1
  self.indent()
  self.write(b"}")
}

///|
/// Print dotted namespace segments and their own export-capable statement list.
fn Printer::namespace_declaration(
  self : Printer,
  id : @ast.NodeId,
  ambient : Bool,
) -> Unit raise @ast.AstError {
  if !self.typescript {
    raise InvalidPayload
  }
  for id = id {
    guard self.tree.data(id) is NamespaceDeclaration(form, name, body) &&
      (self.tree.flags(id) & @ast.RECOVERED) == 0U else {
      raise InvalidPayload
    }
    match form {
      NamespaceKeyword => self.write(b"namespace ")
      ModuleKeyword => self.write(b"module ")
      GlobalAugmentation | DottedSegment => ()
    }
    self.expression(name, 0)
    match body {
      Some(body) if self.tree.kind(body) == NamespaceDeclaration => {
        self.write(b".")
        continue body
      }
      Some(body) => {
        guard self.tree.data(body) is NamespaceBody(items) else {
          raise InvalidPayload
        }
        self.comments_before(self.tree.span(body).start)
        self.write(if self.compact { b"{" } else { b" {" })
        if !self.compact {
          self.newline()
        }
        self.indent_level += 1
        for i in 0..<items.length() {
          self.statement(self.tree.list_at(items, i), modules=true, ambient~)
          if !self.compact {
            self.newline()
          }
        }
        self.comments_before(self.tree.span(body).end)
        self.indent_level -= 1
        self.indent()
        self.write(b"}")
        break
      }
      None => {
        self.comments_before(self.tree.span(id).end)
        self.write(b";")
        break
      }
    }
  }
}
