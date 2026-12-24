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
    is (MethodDefinition(key, value, kind, computed, is_static)
    | TypedMethodDefinition(key, value, kind, computed, is_static)) else {
    raise InvalidPayload
  }
  let (types, parameters, return_type, body) = match self.tree.data(value) {
    FunctionExpression(None, types, parameters, return_type, body) if self.tree.kind(
        body,
      ) ==
      Block => (types, parameters, return_type, Some(body))
    FunctionSignature(None, types, parameters, return_type) if self.typescript =>
      (types, parameters, return_type, None)
    _ => raise InvalidPayload
  }
  let modifiers = if self.tree.kind(id) == TypedMethodDefinition {
    self.tree.flags(id)
  } else {
    0U
  }
  if !self.typescript &&
    (modifiers != 0U || types.length() != 0 || return_type is Some(_)) {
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
  self.class_prefixes(modifiers, is_static)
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
  if (modifiers & @ast.CLASS_OPTIONAL) != 0U {
    self.write(b"?")
  }
  self.comments_before(self.tree.span(value).start)
  self.type_parameters(types)
  let end = if body is Some(body) {
    self.tree.span(body).start
  } else {
    self.tree.span(id).end
  }
  self.typed_parameter_list(parameters, return_type, end)
  if body is Some(body) {
    if !self.compact {
      self.write(b" ")
    }
    self.statement(body, function_body=true)
  } else {
    self.comments_before(end)
    self.write(b";")
  }
  self.depth -= 1
}
