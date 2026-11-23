///|
/// Print source-ordered class members, restoring omitted heritage grouping.
fn Printer::class_definition(
  self : Printer,
  name : @ast.NodeId?,
  super_class : @ast.NodeId?,
  body : @ast.NodeId,
  require_name~ : Bool,
) -> Unit raise @ast.AstError {
  if require_name && name is None {
    raise InvalidPayload
  }
  self.write(b"class")
  if name is Some(name) {
    if self.tree.kind(name) != Identifier {
      raise InvalidPayload
    }
    self.write(b" ")
    self.expression(name, 0)
  }
  if super_class is Some(super_class) {
    self.write(b" extends ")
    // New-without-arguments and call/member heads are valid LHS expressions.
    // Lower-precedence roots (including arrows/await/yield) need parentheses.
    if self.tree.kind(super_class) == UpdateExpression {
      // Neither prefix nor postfix UpdateExpression is an ungrouped LHS.
      self.grouped(super_class)
    } else {
      self.expression(super_class, 16)
    }
  }
  let span = self.tree.span(body)
  if (self.tree.flags(body) & @ast.RECOVERED) != 0U {
    raise InvalidPayload
  }
  guard self.tree.data(body) is ClassBody(members) else { raise InvalidPayload }
  self.comments_before(span.start)
  if !self.compact {
    self.write(b" ")
  }
  self.write(b"{")
  if members.length() > 0 {
    self.indent_level += 1
    if !self.compact {
      self.newline()
    }
    for index in 0..<members.length() {
      let element = self.tree.list_at(members, index)
      self.comments_before(self.tree.span(element).start)
      self.indent()
      match self.tree.kind(element) {
        PropertyDefinition => self.class_field(element)
        MethodDefinition => self.class_method(element)
        StaticBlock => self.class_static_block(element)
        _ => raise InvalidPayload
      }
      if !self.compact {
        self.newline()
      }
    }
    self.comments_before(span.end)
    self.indent_level -= 1
    self.indent()
  }
  self.comments_before(span.end)
  self.write(b"}")
}

///|
/// Print raw field keys and values, inserting an explicit member terminator.
fn Printer::class_field(
  self : Printer,
  id : @ast.NodeId,
) -> Unit raise @ast.AstError {
  self.enter()
  if (self.tree.flags(id) & @ast.RECOVERED) != 0U {
    raise InvalidPayload
  }
  guard self.tree.data(id)
    is PropertyDefinition(key, value, computed, is_static) else {
    raise InvalidPayload
  }
  if is_static {
    self.write(b"static ")
  }
  if computed {
    self.write(b"[")
    self.expression(key, 2)
    let offset = match value {
      Some(value) => self.tree.span(value).start
      None => self.tree.span(id).end
    }
    self.comments_before(offset)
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
  if value is Some(value) {
    self.write(if self.compact { b"=" } else { b" = " })
    self.expression(value, 2)
  }
  self.comments_before(self.tree.span(id).end)
  self.write(b";")
  self.depth -= 1
}
