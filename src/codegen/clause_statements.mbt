///|
/// Emit optional-label break/continue using source-backed identifier spelling.
fn Printer::jump_statement(
  self : Printer,
  id : @ast.NodeId,
) -> Unit raise @ast.AstError {
  let is_continue = self.tree.kind(id) == ContinueStatement
  let label = match self.tree.data(id) {
    BreakStatement(label) | ContinueStatement(label) => label
    _ => raise InvalidPayload
  }
  self.write(if is_continue { b"continue" } else { b"break" })
  if label is Some(label) {
    if self.tree.kind(label) != Identifier {
      raise InvalidPayload
    }
    self.write(b" ")
    self.expression(label, 1)
  }
  self.comments_before(self.tree.span(id).end)
  self.write(b";")
}

///|
/// Emit catch's optional binding and required Block without extra projections.
fn Printer::catch_clause(
  self : Printer,
  id : @ast.NodeId,
) -> Unit raise @ast.AstError {
  guard self.tree.data(id) is CatchClause(parameter, body) &&
    self.tree.kind(body) == Block else {
    raise InvalidPayload
  }
  self.comments_before(self.tree.span(id).start)
  self.write(b"catch")
  if parameter is Some(parameter) {
    if !self.compact {
      self.write(b" ")
    }
    self.write(b"(")
    if self.tree.data(parameter)
      is TypedParameter(binding, Some(annotation), None) &&
      self.tree.flags(parameter) == 0U {
      self.typed_parameter(parameter, binding, Some(annotation), None, true)
    } else {
      if !self.binding_target(parameter, 128 - self.depth) {
        raise InvalidPayload
      }
      self.expression(parameter, 1)
    }
    self.comments_before(self.tree.span(body).start)
    self.write(b")")
  }
  if !self.compact {
    self.write(b" ")
  }
  self.statement(body)
}

///|
/// Emit ordered switch cases, preserving nullable tests and source comments.
fn Printer::switch_statement(
  self : Printer,
  id : @ast.NodeId,
) -> Unit raise @ast.AstError {
  guard self.tree.data(id) is SwitchStatement(discriminant, cases) else {
    raise InvalidPayload
  }
  self.write(if self.compact { b"switch(" } else { b"switch (" })
  self.expression(discriminant, 1)
  self.write(if self.compact { b"){" } else { b") {" })
  if !self.compact {
    self.newline()
  }
  self.indent_level += 1
  for index in 0..<cases.length() {
    let clause = self.tree.list_at(cases, index)
    guard self.tree.data(clause) is SwitchCase(condition, consequent) else {
      raise InvalidPayload
    }
    self.comments_before(self.tree.span(clause).start)
    self.indent()
    if condition is Some(condition) {
      self.write(b"case ")
      self.expression(condition, 1)
    } else {
      self.write(b"default")
    }
    self.write(b":")
    if !self.compact {
      self.newline()
    }
    self.indent_level += 1
    for item in 0..<consequent.length() {
      self.statement(self.tree.list_at(consequent, item))
      if !self.compact {
        self.newline()
      }
    }
    self.comments_before(self.tree.span(clause).end)
    self.indent_level -= 1
  }
  self.comments_before(self.tree.span(id).end)
  self.indent_level -= 1
  self.indent()
  self.write(b"}")
}

///|
/// Emit try/catch/finally only with structurally complete block fields.
fn Printer::try_statement(
  self : Printer,
  id : @ast.NodeId,
) -> Unit raise @ast.AstError {
  guard self.tree.data(id) is TryStatement(block, handler, finalizer) &&
    self.tree.kind(block) == Block &&
    !(handler is None && finalizer is None) else {
    raise InvalidPayload
  }
  self.write(if self.compact { b"try" } else { b"try " })
  self.statement(block)
  if handler is Some(handler) {
    if !self.compact {
      self.write(b" ")
    }
    self.catch_clause(handler)
  }
  if finalizer is Some(finalizer) {
    if self.tree.kind(finalizer) != Block {
      raise InvalidPayload
    }
    self.comments_before(self.tree.span(finalizer).start)
    self.write(if self.compact { b"finally" } else { b" finally " })
    self.statement(finalizer)
  }
}

///|
/// Emit with, throw, debugger and labeled bodies without changing jump semantics.
fn Printer::other_statement(
  self : Printer,
  id : @ast.NodeId,
) -> Unit raise @ast.AstError {
  match self.tree.data(id) {
    WithStatement(object_node, body) => {
      self.write(if self.compact { b"with(" } else { b"with (" })
      self.expression(object_node, 1)
      self.comments_before(self.tree.span(body).start)
      self.write(if self.compact { b")" } else { b") " })
      self.control_body(body)
    }
    ThrowStatement(argument) => {
      self.write(b"throw ")
      self.expression(argument, 1)
      self.comments_before(self.tree.span(id).end)
      self.write(b";")
    }
    LabeledStatement(label, body) => {
      if self.tree.kind(label) != Identifier {
        raise InvalidPayload
      }
      self.expression(label, 1)
      self.write(if self.compact { b":" } else { b": " })
      self.control_body(body)
    }
    DebuggerStatement => {
      self.write(b"debugger")
      self.comments_before(self.tree.span(id).end)
      self.write(b";")
    }
    _ => raise InvalidPayload
  }
}
