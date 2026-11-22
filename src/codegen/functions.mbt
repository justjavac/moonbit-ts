///|
/// Emit both function kinds using the same source-backed header and body.
fn Printer::function(
  self : Printer,
  id : @ast.NodeId,
  name : @ast.NodeId?,
  types : @ast.IndexRange,
  parameters : @ast.IndexRange,
  return_type : @ast.NodeId?,
  body : @ast.NodeId,
  require_name~ : Bool,
) -> Unit raise @ast.AstError {
  if types.length() != 0 ||
    return_type is Some(_) ||
    self.tree.kind(body) != Block ||
    (require_name && name is None) {
    raise InvalidPayload
  }
  let flags = self.tree.flags(id)
  if (flags & @ast.ASYNC) != 0U {
    self.write(b"async ")
  }
  self.write(b"function")
  if (flags & @ast.GENERATOR) != 0U {
    self.write(b"*")
  }
  if name is Some(name) {
    if self.tree.kind(name) != Identifier {
      raise InvalidPayload
    }
    self.write(b" ")
    self.expression(name, 0)
  }
  self.write(b"(")
  for index in 0..<parameters.length() {
    let parameter = self.tree.list_at(parameters, index)
    if (self.tree.flags(parameter) & @ast.RECOVERED) != 0U {
      raise InvalidPayload
    }
    match self.tree.data(parameter) {
      Identifier(_) | ArrayPattern(_) | ObjectPattern(_) => ()
      AssignmentPattern(target, _) =>
        if !(self.tree.kind(target)
          is (Identifier | ArrayPattern | ObjectPattern)) {
          raise InvalidPayload
        }
      RestElement(target) =>
        if index + 1 != parameters.length() ||
          !(self.tree.kind(target)
          is (Identifier | ArrayPattern | ObjectPattern)) {
          raise InvalidPayload
        }
      _ => raise InvalidPayload
    }
    if !self.binding_target(parameter, self.max_depth - self.depth) {
      raise InvalidPayload
    }
    if index > 0 {
      self.write(if self.compact { b"," } else { b", " })
    }
    self.expression(parameter, 2)
  }
  self.comments_before(self.tree.span(body).start)
  self.write(b")")
  if !self.compact {
    self.write(b" ")
  }
  self.statement(body, function_body=true)
}
