///|
/// Keep rare phase/diagnostic branches outside the recursive expression frame.
fn Printer::import_expression(
  self : Printer,
  id : @ast.NodeId,
  source : @ast.NodeId,
  options : @ast.NodeId?,
  end : Int32,
) -> Unit raise @ast.AstError {
  if (self.tree.flags(id) & @ast.RECOVERED) != 0U {
    raise InvalidPayload
  }
  self.write(
    match self.tree.import_phase(id) {
      Evaluate => b"import("
      Source => b"import.source("
      Defer => b"import.defer("
    },
  )
  self.expression(source, 2)
  if options is Some(options) {
    self.write(if self.compact { b"," } else { b", " })
    self.expression(options, 2)
  }
  self.comments_before(end)
  self.write(b")")
}

///|
/// Reject diagnosed meta properties while retaining normal Name-child printing.
fn Printer::meta_property(
  self : Printer,
  id : @ast.NodeId,
  meta : @ast.NodeId,
  property : @ast.NodeId,
) -> Unit raise @ast.AstError {
  if (self.tree.flags(id) & @ast.RECOVERED) != 0U {
    raise InvalidPayload
  }
  self.expression(meta, 0)
  self.write(b".")
  self.expression(property, 0)
}
