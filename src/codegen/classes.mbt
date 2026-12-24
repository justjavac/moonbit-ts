///|
/// Print source-ordered class members, restoring omitted heritage grouping.
fn Printer::class_definition(
  self : Printer,
  name : @ast.NodeId?,
  super_class : @ast.NodeId?,
  body : @ast.NodeId,
  require_name~ : Bool,
  typed? : @ast.NodeId,
) -> Unit raise @ast.AstError {
  if require_name && name is None {
    raise InvalidPayload
  }
  if typed is Some(id) {
    if !self.typescript {
      raise InvalidPayload
    }
    if (self.tree.flags(id) & @ast.ABSTRACT_CLASS) != 0U {
      self.write(b"abstract ")
    }
  }
  self.write(b"class")
  if name is Some(name) {
    if self.tree.kind(name) != Identifier {
      raise InvalidPayload
    }
    self.write(b" ")
    self.expression(name, 0)
  }
  if typed is Some(id) &&
    self.tree.data(id)
    is (TypedClassDeclaration(_, types, _, _, _)
    | TypedClassExpression(_, types, _, _, _)) {
    self.type_parameters(types)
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
  if typed is Some(id) &&
    self.tree.data(id)
    is (TypedClassDeclaration(_, _, _, interfaces, _)
    | TypedClassExpression(_, _, _, interfaces, _)) &&
    interfaces.length() > 0 {
    self.write(b" implements ")
    for i in 0..<interfaces.length() {
      if i > 0 {
        self.write(if self.compact { b"," } else { b", " })
      }
      self.type_node(self.tree.list_at(interfaces, i))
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
        PropertyDefinition | TypedPropertyDefinition =>
          self.class_field(element)
        IndexSignature if self.typescript => {
          self.type_node(element)
          self.write(b";")
        }
        MethodDefinition | TypedMethodDefinition => self.class_method(element)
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
  let (key, annotation, value, computed, is_static, flags) = match
    self.tree.data(id) {
    PropertyDefinition(key, value, computed, is_static) =>
      (key, None, value, computed, is_static, 0U)
    TypedPropertyDefinition(key, annotation, value, computed, is_static) if self.typescript =>
      (key, annotation, value, computed, is_static, self.tree.flags(id))
    _ => raise InvalidPayload
  }
  self.class_prefixes(flags, is_static)
  if computed {
    self.write(b"[")
    self.expression(key, 2)
    let offset = match (annotation, value) {
      (Some(annotation), _) => self.tree.span(annotation).start
      (None, Some(value)) => self.tree.span(value).start
      (None, None) => self.tree.span(id).end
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
  if (flags & @ast.CLASS_OPTIONAL) != 0U {
    self.write(b"?")
  }
  if (flags & @ast.CLASS_DEFINITE) != 0U {
    self.write(b"!")
  }
  if annotation is Some(annotation) {
    self.write(if self.compact { b":" } else { b": " })
    self.type_node(annotation)
  }
  if value is Some(value) {
    self.write(if self.compact { b"=" } else { b" = " })
    self.expression(value, 2)
  }
  self.comments_before(self.tree.span(id).end)
  self.write(b";")
  self.depth -= 1
}

///|
fn Printer::class_prefixes(
  self : Printer,
  flags : UInt32,
  is_static : Bool,
) -> Unit raise @ast.AstError {
  if (flags & @ast.CLASS_DECLARE) != 0U {
    self.write(b"declare ")
  }
  if (flags & @ast.CLASS_PUBLIC) != 0U {
    self.write(b"public ")
  }
  if (flags & @ast.CLASS_PROTECTED) != 0U {
    self.write(b"protected ")
  }
  if (flags & @ast.CLASS_PRIVATE) != 0U {
    self.write(b"private ")
  }
  if is_static {
    self.write(b"static ")
  }
  if (flags & @ast.CLASS_ABSTRACT) != 0U {
    self.write(b"abstract ")
  }
  if (flags & @ast.CLASS_OVERRIDE) != 0U {
    self.write(b"override ")
  }
  if (flags & @ast.CLASS_READONLY) != 0U {
    self.write(b"readonly ")
  }
}
