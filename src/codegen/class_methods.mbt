///|
/// Emit method prefixes and keys with the shared function parameters and body.
fn Printer::class_method(
  self : Printer,
  id : @ast.NodeId,
) -> Unit raise @ast.AstError {
  self.enter()
  if (self.tree.flags(id) & @ast.RECOVERED) != 0U {
    raise InvalidPayload
  }
  guard self.tree.data(id)
    is MethodDefinition(key, value, kind, computed, is_static) else {
    raise InvalidPayload
  }
  guard self.tree.data(value)
    is FunctionExpression(None, types, parameters, return_type, body) &&
    types.length() == 0 &&
    return_type is None &&
    self.tree.kind(body) == Block else {
    raise InvalidPayload
  }
  let flags = self.tree.flags(value)
  if (flags & @ast.RECOVERED) != 0U ||
    (kind == Constructor && (computed || is_static)) ||
    (kind != Method && (flags & (@ast.ASYNC | @ast.GENERATOR)) != 0U) ||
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
  // A prefix comment may contain a line terminator before `async`. Drain it
  // before emitting the contiguous async/key pair, including computed keys.
  self.comments_before(self.tree.span(key).start)
  self.indent()
  if is_static {
    self.write(b"static ")
  }
  match kind {
    Get => self.write(b"get ")
    Set => self.write(b"set ")
    Method | Constructor => {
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
      is (Identifier
      | PrivateIdentifier
      | StringLiteral
      | NumericLiteral
      | BigIntLiteral)) {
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
  self.depth -= 1
}
