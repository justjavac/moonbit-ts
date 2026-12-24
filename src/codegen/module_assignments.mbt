///|
/// Emit TypeScript-specific module assignments without generating runtime code.
fn Printer::module_assignment(
  self : Printer,
  id : @ast.NodeId,
  modules : Bool,
) -> Unit raise @ast.AstError {
  if !self.typescript ||
    !(modules || (self.depth == 1 && self.tree.source_type() == CommonJs)) {
    raise InvalidPayload
  }
  let equals = if self.compact { b"=" } else { b" = " }
  match self.tree.data(id) {
    ImportEqualsDeclaration(binding, target) => {
      self.write(b"import ")
      ignore(self.type_only_module_modifier(id))
      self.import_name(binding, true)
      self.write(equals)
      if self.tree.data(target) is ExternalModuleReference(source) {
        if (self.tree.flags(target) & @ast.RECOVERED) != 0U ||
          self.tree.kind(source) != StringLiteral {
          raise InvalidPayload
        }
        self.comments_before(self.tree.span(target).start)
        self.write(b"require(")
        self.expression(source, 0)
        self.comments_before(self.tree.span(target).end)
        self.write(b")")
      } else {
        self.type_node(target)
      }
    }
    ExportEqualsDeclaration(value) => {
      self.write(b"export")
      self.write(equals)
      self.expression(value, 2)
    }
    _ => raise InvalidPayload
  }
  self.comments_before(self.tree.span(id).end)
  self.write(b";")
}
