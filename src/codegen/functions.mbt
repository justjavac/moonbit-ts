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
  self.parameters(parameters, self.tree.span(body).start)
  if !self.compact {
    self.write(b" ")
  }
  self.statement(body, function_body=true)
}

///|
/// Share binding/default/rest validation and source comments across function heads.
fn Printer::parameters(
  self : Printer,
  parameters : @ast.IndexRange,
  body_start : Int32,
) -> Unit raise @ast.AstError {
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
  self.comments_before(body_start)
  self.write(b")")
}

///|
/// Arrows bind at assignment precedence and expression bodies exclude a bare brace.
fn Printer::arrow(
  self : Printer,
  id : @ast.NodeId,
  types : @ast.IndexRange,
  parameters : @ast.IndexRange,
  return_type : @ast.NodeId?,
  body : @ast.NodeId,
  expression_body : Bool,
  parent : Int32,
) -> Unit raise @ast.AstError {
  if types.length() != 0 ||
    return_type is Some(_) ||
    (self.tree.kind(body) == Block) == expression_body {
    raise InvalidPayload
  }
  let parens = parent > 2
  if parens {
    self.write(b"(")
  }
  if (self.tree.flags(id) & @ast.ASYNC) != 0U {
    self.write(b"async ")
  }
  self.parameters(parameters, self.tree.span(body).start)
  self.write(if self.compact { b"=>" } else { b" => " })
  if expression_body {
    if self.statement_needs_grouping(body, functions=false) {
      self.grouped(body)
    } else {
      self.expression(body, 2, leading=true)
    }
  } else {
    self.statement(body, function_body=true)
  }
  if parens {
    self.comments_before(self.tree.span(id).end)
    self.write(b")")
  }
}
