///|
/// Print a static block's direct statement list and all attached comments.
fn Printer::class_static_block(
  self : Printer,
  id : @ast.NodeId,
) -> Unit raise @ast.AstError {
  self.enter()
  if (self.tree.flags(id) & @ast.RECOVERED) != 0U {
    raise InvalidPayload
  }
  guard self.tree.data(id) is StaticBlock(body) else { raise InvalidPayload }
  let span = self.tree.span(id)
  self.write(if self.compact { b"static{" } else { b"static {" })
  self.indent_level += 1
  if !self.compact {
    self.newline()
  }
  for index in 0..<body.length() {
    self.statement(self.tree.list_at(body, index))
    if !self.compact {
      self.newline()
    }
  }
  self.comments_before(span.end)
  self.indent_level -= 1
  self.indent()
  self.write(b"}")
  self.depth -= 1
}
