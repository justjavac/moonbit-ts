///|
/// Print source-backed quasis and substitutions, preserving tagged undefined TV.
fn Printer::template(
  self : Printer,
  id : @ast.NodeId,
  tagged : Bool,
) -> Unit raise @ast.AstError {
  if (self.tree.flags(id) & @ast.RECOVERED) != 0U {
    raise InvalidPayload
  }
  let (quasis, substitutions, types) = match self.tree.data(id) {
    TemplateLiteral(quasis, expressions) => (quasis, expressions, false)
    TemplateLiteralType(quasis, substitutions) => (quasis, substitutions, true)
    _ => raise InvalidPayload
  }
  self.comments_before(self.tree.span(id).start)
  self.write(b"`")
  for i in 0..<quasis.length() {
    let quasi = self.tree.list_at(quasis, i)
    guard self.tree.data(quasi) is TemplateElement(raw, _, invalid_escape) else {
      raise InvalidPayload
    }
    if (self.tree.flags(quasi) & @ast.RECOVERED) != 0U ||
      (invalid_escape && !tagged) {
      raise InvalidPayload
    }
    if i > 0 {
      self.comments_before(self.tree.span(quasi).start)
      self.write(b"}")
    }
    self.write(self.bytes[raw.start:raw.end])
    if i < substitutions.length() {
      self.write(b"${")
      let child = self.tree.list_at(substitutions, i)
      if types {
        self.type_node(child)
      } else {
        self.expression(child, 0)
      }
    }
  }
  self.write(b"`")
}
