///|
/// Print direct class fields, restoring LHS grouping for omitted parentheses.
fn Printer::class_definition(
  self : Printer,
  name : @ast.NodeId?,
  super_class : @ast.NodeId?,
  body : @ast.NodeId,
  require_name~ : Bool,
) -> Unit raise @ast.AstError {
  if require_name && name is None {
    raise InvalidPayload
  }
  self.write(b"class")
  if name is Some(name) {
    if self.tree.kind(name) != Identifier {
      raise InvalidPayload
    }
    self.write(b" ")
    self.expression(name, 0)
  }
  if super_class is Some(super_class) {
    self.write(b" extends ")
    // New-without-arguments and call/member heads are valid LHS expressions.
    // Lower-precedence roots (including arrows/await/yield) need parentheses.
    if self.tree.kind(super_class) == UpdateExpression {
      // Neither prefix nor postfix UpdateExpression is an ungrouped LHS.
      self.grouped(super_class)
    } else {
      self.expression(super_class, 16)
    }
  }
  let span = self.tree.span(body)
  if (self.tree.flags(body) & @ast.RECOVERED) != 0U {
    raise InvalidPayload
  }
  guard self.tree.data(body) is ClassBody(members) && members.length() == 0 else {
    raise InvalidPayload
  }
  self.comments_before(span.start)
  if !self.compact {
    self.write(b" ")
  }
  self.write(b"{")
  self.comments_before(span.end)
  self.write(b"}")
}
