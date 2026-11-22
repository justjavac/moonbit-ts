///|
/// Follow statement tails that can consume an outer else clause.
fn Printer::takes_else(
  self : Printer,
  id : @ast.NodeId,
) -> Bool raise @ast.AstError {
  for current = id {
    match self.tree.data(current) {
      IfStatement(_, _, None) => break true
      IfStatement(_, _, Some(alternate)) => continue alternate
      WhileStatement(_, body)
      | ForStatement(_, _, _, body)
      | ForInStatement(_, _, body)
      | ForOfStatement(_, _, body, _) => continue body
      WithStatement(_, body) | LabeledStatement(_, body) => continue body
      _ => break false
    }
  }
}

///|
/// Add a syntactic block only when a builder's consequent could steal else.
fn Printer::control_body(
  self : Printer,
  id : @ast.NodeId,
  protect_else~ : Bool = false,
) -> Unit raise @ast.AstError {
  if protect_else && self.takes_else(id) {
    self.write(b"{")
    if !self.compact {
      self.newline()
    }
    self.indent_level += 1
    self.statement(id)
    if !self.compact {
      self.newline()
    }
    self.indent_level -= 1
    self.indent()
    self.write(b"}")
  } else {
    self.statement(id)
  }
}

///|
/// Emit six control kinds with source-order comments and bounded expressions.
fn Printer::control_statement(
  self : Printer,
  id : @ast.NodeId,
) -> Unit raise @ast.AstError {
  let span = self.tree.span(id)
  match self.tree.data(id) {
    IfStatement(condition, consequent, alternate) => {
      self.write(if self.compact { b"if(" } else { b"if (" })
      self.expression(condition, 1)
      self.comments_before(self.tree.span(consequent).start)
      self.write(b")")
      if !self.compact {
        self.write(b" ")
      }
      self.control_body(consequent, protect_else=alternate is Some(_))
      if alternate is Some(alternate) {
        self.comments_before(self.tree.span(alternate).start)
        self.indent()
        if !self.compact {
          self.write(b" ")
        }
        self.write(b"else")
        if !self.compact || self.tree.kind(alternate) != Block {
          self.write(b" ")
        }
        self.control_body(alternate)
      }
    }
    WhileStatement(condition, body) => {
      self.write(if self.compact { b"while(" } else { b"while (" })
      self.expression(condition, 1)
      self.comments_before(self.tree.span(body).start)
      self.write(b")")
      if !self.compact {
        self.write(b" ")
      }
      self.control_body(body)
    }
    DoWhileStatement(body, condition) => {
      self.write(b"do")
      if !self.compact || self.tree.kind(body) != Block {
        self.write(b" ")
      }
      self.control_body(body)
      self.comments_before(self.tree.span(condition).start)
      self.indent()
      if !self.compact {
        self.write(b" ")
      }
      self.write(if self.compact { b"while(" } else { b"while (" })
      self.expression(condition, 1)
      self.comments_before(span.end)
      self.write(b");")
    }
    ForStatement(initializer, condition, update, body) => {
      self.write(if self.compact { b"for(" } else { b"for (" })
      if initializer is Some(initializer) {
        if self.tree.kind(initializer) == VariableStatement {
          self.variable_header(
            initializer,
            require_initializer=true,
            no_in=true,
          )
        } else {
          self.for_initializer(initializer)
        }
      }
      self.write(b";")
      if condition is Some(condition) {
        if !self.compact {
          self.write(b" ")
        }
        self.expression(condition, 1)
      }
      self.write(b";")
      if update is Some(update) {
        if !self.compact {
          self.write(b" ")
        }
        self.expression(update, 1)
      }
      self.comments_before(self.tree.span(body).start)
      self.write(b")")
      if !self.compact {
        self.write(b" ")
      }
      self.control_body(body)
    }
    ForInStatement(left, right, body) => {
      self.write(if self.compact { b"for(" } else { b"for (" })
      self.for_left(left, is_in=true)
      self.write(b" in ")
      self.expression(right, 1)
      self.comments_before(self.tree.span(body).start)
      self.write(b")")
      if !self.compact {
        self.write(b" ")
      }
      self.control_body(body)
    }
    ForOfStatement(left, right, body, is_await) => {
      self.write(
        if is_await {
          if self.compact {
            b"for await("
          } else {
            b"for await ("
          }
        } else if self.compact {
          b"for("
        } else {
          b"for ("
        },
      )
      self.for_left(left, is_in=false, is_await~)
      self.write(b" of ")
      self.expression(right, 2)
      self.comments_before(self.tree.span(body).start)
      self.write(b")")
      if !self.compact {
        self.write(b" ")
      }
      self.control_body(body)
    }
    _ => raise InvalidPayload
  }
}
