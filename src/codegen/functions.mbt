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
  if self.tree.kind(body) != Block || (require_name && name is None) {
    raise InvalidPayload
  }
  self.function_head(
    id,
    name,
    types,
    parameters,
    return_type,
    self.tree.span(body).start,
  )
  if !self.compact {
    self.write(b" ")
  }
  self.statement(body, function_body=true)
}

///|
fn Printer::function_head(
  self : Printer,
  id : @ast.NodeId,
  name : @ast.NodeId?,
  types : @ast.IndexRange,
  parameters : @ast.IndexRange,
  return_type : @ast.NodeId?,
  end : Int32,
) -> Unit raise @ast.AstError {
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
  self.type_parameters(types)
  self.typed_parameter_list(parameters, return_type, end)
}

///|
fn Printer::function_signature(
  self : Printer,
  id : @ast.NodeId,
  name : @ast.NodeId?,
  types : @ast.IndexRange,
  parameters : @ast.IndexRange,
  return_type : @ast.NodeId?,
) -> Unit raise @ast.AstError {
  if !self.typescript {
    raise InvalidPayload
  }
  let end = self.tree.span(id).end
  self.function_head(id, name, types, parameters, return_type, end)
  self.comments_before(end)
  self.write(b";")
}

///|
/// Share binding/default/rest validation and source comments across function heads.
fn Printer::parameters(
  self : Printer,
  parameters : @ast.IndexRange,
  body_start : Int32,
  brackets~ : Bool = false,
) -> Unit raise @ast.AstError {
  self.write(if brackets { b"[" } else { b"(" })
  for index in 0..<parameters.length() {
    let parameter = self.tree.list_at(parameters, index)
    if (self.tree.flags(parameter) & @ast.RECOVERED) != 0U {
      raise InvalidPayload
    }
    if index > 0 {
      self.write(if self.compact { b"," } else { b", " })
    }
    let parameter = if self.tree.data(parameter) is ParameterProperty(value) {
      if !self.typescript {
        raise InvalidPayload
      }
      self.comments_before(self.tree.span(parameter).start)
      self.class_prefixes(self.tree.flags(parameter), false)
      value
    } else {
      parameter
    }
    match self.tree.data(parameter) {
      TypedParameter(binding, annotation, initializer) => {
        self.typed_parameter(
          parameter,
          binding,
          annotation,
          initializer,
          index + 1 == parameters.length(),
        )
        continue
      }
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
    self.expression(parameter, 2)
  }
  self.comments_before(body_start)
  self.write(if brackets { b"]" } else { b")" })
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
  if (self.tree.kind(body) == Block) == expression_body {
    raise InvalidPayload
  }
  let parens = parent > 2
  if parens {
    self.write(b"(")
  }
  if (self.tree.flags(id) & @ast.ASYNC) != 0U {
    self.write(b"async ")
  }
  self.type_parameters(
    types,
    trailing_comma=types.length() == 1 && self.tree.lang() == Tsx,
  )
  self.typed_parameter_list(parameters, return_type, self.tree.span(body).start)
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
