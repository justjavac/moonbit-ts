///|
/// Emit a method's anonymous function payload without the function keyword.
fn Printer::object_method(
  self : Printer,
  key : @ast.NodeId,
  value : @ast.NodeId,
  kind : @ast.PropertyKind,
  computed : Bool,
) -> Unit raise @ast.AstError {
  guard self.tree.data(value)
    is FunctionExpression(None, types, parameters, None, body) else {
    raise InvalidPayload
  }
  let flags = self.tree.flags(value)
  if types.length() != 0 ||
    self.tree.kind(body) != Block ||
    (kind != Init && (flags & (@ast.ASYNC | @ast.GENERATOR)) != 0U) ||
    (kind == Get && parameters.length() != 0) ||
    (
      kind == Set &&
      (
        parameters.length() != 1 ||
        self.tree.kind(self.tree.list_at(parameters, 0)) == RestElement
      )
    ) {
    raise InvalidPayload
  }
  // Preserve comment order without moving a prefix newline between async and
  // its method key, where the grammar forbids a line terminator.
  self.comments_before(self.tree.span(key).start)
  self.indent()
  match kind {
    Get => self.write(b"get ")
    Set => self.write(b"set ")
    Init => {
      if (flags & @ast.ASYNC) != 0U {
        self.write(b"async ")
      }
      if (flags & @ast.GENERATOR) != 0U {
        self.write(b"*")
      }
    }
  }
  if computed {
    self.write(b"[")
    self.expression(key, 2)
    self.comments_before(self.tree.span(value).start)
    self.write(b"]")
  } else {
    if !(self.tree.kind(key)
      is (Identifier | StringLiteral | NumericLiteral | BigIntLiteral)) {
      raise InvalidPayload
    }
    self.expression(key, 0)
  }
  self.comments_before(self.tree.span(value).start)
  self.parameters(parameters, self.tree.span(body).start)
  if !self.compact {
    self.write(b" ")
  }
  self.statement(body, function_body=true)
}
