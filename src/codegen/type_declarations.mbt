///|
fn Printer::type_declaration(
  self : Printer,
  id : @ast.NodeId,
) -> Unit raise @ast.AstError {
  if !self.typescript {
    raise InvalidPayload
  }
  let span = self.tree.span(id)
  match self.tree.data(id) {
    TypeAliasDeclaration(name, types, value) => {
      self.write(b"type ")
      self.type_node(name)
      self.type_parameters(types)
      self.write(if self.compact { b"=" } else { b" = " })
      self.type_node(value)
      self.comments_before(span.end)
      self.write(b";")
    }
    InterfaceDeclaration(name, types, bases, body) => {
      self.write(b"interface ")
      self.type_node(name)
      self.type_parameters(types)
      if bases.length() > 0 {
        self.write(b" extends ")
        for i in 0..<bases.length() {
          if i > 0 {
            self.write(if self.compact { b"," } else { b", " })
          }
          self.type_node(self.tree.list_at(bases, i))
        }
      }
      if !self.compact {
        self.write(b" ")
      }
      self.type_node(body)
    }
    _ => raise InvalidPayload
  }
}
