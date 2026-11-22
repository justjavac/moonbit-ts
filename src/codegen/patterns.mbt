///|
/// Emit a default while leaving its initializer as an ordinary expression.
fn Printer::pattern_default(
  self : Printer,
  left : @ast.NodeId,
  right : @ast.NodeId,
  end : Int32,
  parent : Int32,
) -> Unit raise @ast.AstError {
  let parens = 2 < parent
  if parens {
    self.write(b"(")
  }
  self.expression(left, 3)
  self.write(if self.compact { b"=" } else { b" = " })
  self.expression(right, 2)
  if parens {
    self.comments_before(end)
    self.write(b")")
  }
}

///|
/// Emit one init/shorthand/computed pattern property without rewriting raw names.
fn Printer::pattern_property(
  self : Printer,
  id : @ast.NodeId,
) -> Unit raise @ast.AstError {
  if (self.tree.flags(id) & @ast.RECOVERED) != 0U {
    raise InvalidPayload
  }
  self.comments_before(self.tree.span(id).start)
  guard self.tree.data(id) is PatternProperty(key, value, shorthand, computed) else {
    raise InvalidPayload
  }
  if shorthand {
    let left = match self.tree.data(value) {
      AssignmentPattern(left, _) => left
      Identifier(_) => value
      _ => raise InvalidPayload
    }
    if computed ||
      self.tree.kind(key) != Identifier ||
      self.tree.kind(left) != Identifier ||
      self.tree.raw_text(key) != self.tree.raw_text(left) {
      raise InvalidPayload
    }
    self.expression(value, 2)
  } else {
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
    self.write(if self.compact { b":" } else { b": " })
    self.expression(value, 2)
  }
}

///|
/// Emit the shared source-order pattern property list and its final rest.
fn Printer::pattern_object(
  self : Printer,
  properties : @ast.IndexRange,
  end : Int32,
) -> Unit raise @ast.AstError {
  self.write(b"{")
  if properties.length() > 0 && !self.compact {
    self.write(b" ")
  }
  for index in 0..<properties.length() {
    if index > 0 {
      self.write(if self.compact { b"," } else { b", " })
    }
    let property = self.tree.list_at(properties, index)
    if self.tree.kind(property) == RestElement {
      self.expression(property, 2)
    } else {
      self.pattern_property(property)
    }
  }
  if properties.length() > 0 && !self.compact {
    self.write(b" ")
  }
  self.comments_before(end)
  self.write(b"}")
}

///|
/// Validate binding target classes; computed keys and default RHS are expressions.
fn Printer::binding_target(
  self : Printer,
  id : @ast.NodeId,
  remaining : Int32,
) -> Bool raise @ast.AstError {
  if remaining < 1 {
    raise InvalidPayload
  }
  match self.tree.data(id) {
    Identifier(_) => true
    ArrayPattern(values) | ObjectPattern(values) => {
      for index in 0..<values.length() {
        let child = self.tree.list_at(values, index)
        if self.tree.kind(child) != ArrayHole &&
          !self.binding_target(child, remaining - 1) {
          return false
        }
      }
      true
    }
    AssignmentPattern(left, _)
    | RestElement(left)
    | PatternProperty(_, left, _, _) => self.binding_target(left, remaining - 1)
    _ => false
  }
}
