///|
/// Emit a type node and its qualified name or source-ordered arguments.
fn Printer::type_node(
  self : Printer,
  id : @ast.NodeId,
  minimum~ : Int32 = 0,
) -> Unit raise @ast.AstError {
  self.enter()
  let span = self.tree.span(id)
  if (self.tree.flags(id) & @ast.RECOVERED) != 0U {
    raise InvalidPayload
  }
  self.comments_before(span.start)
  self.indent()
  let data = self.tree.data(id)
  let precedence = match data {
    TypeSignature(FunctionType | ConstructorType, _, _, _, _)
    | TypePredicate(_, _)
    | ConditionalType(_, _, _, _) => 0
    UnionType(_) => 1
    IntersectionType(_) => 2
    TypeOperator(_, _) | InferType(_) => 3
    _ => 4
  }
  let grouped = precedence < minimum
  if grouped {
    self.write(b"(")
  }
  match data {
    KeywordType(keyword) => self.write(keyword.spelling())
    Identifier(_) => self.write(self.tree.raw_text(id))
    QualifiedTypeName(left, right) => {
      self.type_node(left)
      self.write(b".")
      self.type_node(right)
    }
    TypeReference(name, arguments) | TypeQuery(name, arguments) => {
      if data is TypeQuery(_, _) {
        self.write(b"typeof ")
      }
      self.type_node(name)
      if (self.tree.flags(id) & @ast.TYPE_ARGUMENTS_PRESENT) != 0U {
        self.type_arguments(arguments, end=span.end)
      }
    }
    LiteralType(value) => self.expression(value, 0)
    TemplateLiteralType(_, _) => self.template(id, false)
    ImportType(argument, attributes, qualifier, arguments) =>
      self.import_type(
        argument,
        attributes,
        qualifier,
        arguments,
        self.tree.flags(id),
        span.end,
      )
    ParenthesizedType(child) => {
      self.write(b"(")
      self.type_node(child)
      self.comments_before(span.end)
      self.write(b")")
    }
    ArrayType(child) => {
      self.type_node(child, minimum=4)
      self.comments_before(span.end)
      self.write(b"[]")
    }
    IndexedAccessType(base, index) => {
      self.type_node(base, minimum=4)
      self.write(b"[")
      self.type_node(index)
      self.comments_before(span.end)
      self.write(b"]")
    }
    ConditionalType(check, constraint, consequent, alternate) => {
      self.type_node(check, minimum=1)
      self.write(b" extends ")
      self.type_node(constraint, minimum=1)
      self.write(if self.compact { b"?" } else { b" ? " })
      self.type_node(consequent)
      self.write(if self.compact { b":" } else { b" : " })
      self.type_node(alternate)
    }
    InferType(parameter) => {
      self.write(b"infer ")
      guard self.tree.data(parameter) is TypeParameter(name, constraint, None) else {
        raise InvalidPayload
      }
      self.type_node(name)
      if constraint is Some(constraint) {
        self.write(b" extends ")
        self.type_node(constraint, minimum=1)
      }
    }
    TypeOperator(child, operator) => {
      self.write(operator.spelling())
      self.write(b" ")
      self.type_node(child, minimum=3)
    }
    TupleType(items) => {
      self.write(b"[")
      for i in 0..<items.length() {
        if i > 0 {
          self.write(if self.compact { b"," } else { b", " })
        }
        self.type_node(self.tree.list_at(items, i))
      }
      self.comments_before(span.end)
      self.write(b"]")
    }
    TupleElement(label, annotation) => {
      let flags = self.tree.flags(id)
      let optional = (flags & @ast.TUPLE_OPTIONAL) != 0U
      if (flags & @ast.TUPLE_REST) != 0U {
        self.write(b"...")
      }
      if label is Some(label) {
        self.type_node(label)
        if optional {
          self.write(b"?")
        }
        self.write(if self.compact { b":" } else { b": " })
      }
      self.type_node(annotation)
      if label is None && optional {
        self.write(b"?")
      }
    }
    TypeLiteral(items) => self.type_literal(items, span.end)
    MappedType(
      parameter,
      name_type,
      value_type,
      members,
      readonly_modifier,
      optional,
    ) =>
      self.mapped_type(
        parameter,
        name_type,
        value_type,
        members,
        readonly_modifier,
        optional,
        span.end,
      )
    PropertySignature(key, annotation, initializer) => {
      let flags = self.tree.flags(id)
      self.type_member_prefix(flags)
      self.type_member_name(key, flags)
      if annotation is Some(annotation) {
        self.write(if self.compact { b":" } else { b": " })
        self.type_node(annotation)
      }
      if initializer is Some(value) {
        self.write(if self.compact { b"=" } else { b" = " })
        self.expression(value, 2)
      }
    }
    TypeSignature(kind, key, types, parameters, result) =>
      self.type_signature(id, kind, key, types, parameters, result)
    TypePredicate(name, annotation) => {
      if (self.tree.flags(id) & @ast.ASSERTS_PREDICATE) != 0U {
        self.write(b"asserts ")
      }
      self.type_node(name)
      if annotation is Some(annotation) {
        self.write(b" is ")
        self.type_node(annotation)
      }
    }
    UnionType(items) | IntersectionType(items) => {
      let bar = precedence == 1
      let separator = match (bar, self.compact) {
        (true, true) => b"|"
        (true, false) => b" | "
        (false, true) => b"&"
        (false, false) => b" & "
      }
      if items.length() == 1 {
        self.write(if bar { b"|" } else { b"&" })
        if !self.compact {
          self.write(b" ")
        }
      }
      for i in 0..<items.length() {
        if i > 0 {
          self.write(separator)
        }
        self.type_node(self.tree.list_at(items, i), minimum=precedence + 1)
      }
    }
    _ => raise InvalidPayload
  }
  if grouped {
    self.write(b")")
  }
  self.depth -= 1
}

///|
fn Printer::type_arguments(
  self : Printer,
  arguments : @ast.IndexRange,
  end? : Int32,
) -> Unit raise @ast.AstError {
  self.write(b"<")
  for i in 0..<arguments.length() {
    if i > 0 {
      self.write(if self.compact { b"," } else { b", " })
    }
    self.type_node(self.tree.list_at(arguments, i))
  }
  if end is Some(end) {
    self.comments_before(end)
  }
  self.write(b">")
}
