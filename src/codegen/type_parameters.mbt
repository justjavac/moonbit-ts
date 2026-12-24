///|
fn Printer::type_parameters(
  self : Printer,
  types : @ast.IndexRange,
  trailing_comma~ : Bool = false,
) -> Unit raise @ast.AstError {
  if types.length() == 0 {
    return
  }
  if !self.typescript {
    raise InvalidPayload
  }
  self.write(b"<")
  for i in 0..<types.length() {
    if i > 0 {
      self.write(if self.compact { b"," } else { b", " })
    }
    let parameter = self.tree.list_at(types, i)
    guard (self.tree.flags(parameter) & @ast.RECOVERED) == 0U &&
      self.tree.data(parameter) is TypeParameter(name, constraint, default_type) else {
      raise InvalidPayload
    }
    self.expression(name, 0)
    if constraint is Some(constraint) {
      self.write(b" extends ")
      self.type_node(constraint)
    }
    if default_type is Some(default_type) {
      self.write(if self.compact { b"=" } else { b" = " })
      self.type_node(default_type)
    }
  }
  self.write(if trailing_comma { b",>" } else { b">" })
}

///|
fn Printer::typed_parameter_list(
  self : Printer,
  parameters : @ast.IndexRange,
  return_type : @ast.NodeId?,
  body_start : Int32,
) -> Unit raise @ast.AstError {
  if return_type is Some(annotation) {
    if !self.typescript {
      raise InvalidPayload
    }
    self.parameters(parameters, self.tree.span(annotation).start)
    self.write(if self.compact { b":" } else { b": " })
    self.type_node(annotation)
  } else {
    self.parameters(parameters, body_start)
  }
}

///|
fn Printer::typed_parameter(
  self : Printer,
  parameter : @ast.NodeId,
  binding : @ast.NodeId,
  annotation : @ast.NodeId?,
  initializer : @ast.NodeId?,
  last : Bool,
) -> Unit raise @ast.AstError {
  if !self.typescript ||
    !self.binding_target(binding, self.max_depth - self.depth) {
    raise InvalidPayload
  }
  let flags = self.tree.flags(parameter)
  self.comments_before(self.tree.span(parameter).start)
  if (flags & @ast.PARAMETER_REST) != 0U {
    if !last {
      raise InvalidPayload
    }
    self.write(b"...")
  }
  self.expression(binding, 2)
  if (flags & @ast.PARAMETER_OPTIONAL) != 0U {
    self.write(b"?")
  }
  if annotation is Some(annotation) {
    self.write(if self.compact { b":" } else { b": " })
    self.type_node(annotation)
  }
  if initializer is Some(initializer) {
    self.write(if self.compact { b"=" } else { b" = " })
    self.expression(initializer, 2)
  }
}
