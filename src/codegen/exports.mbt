///|
fn Printer::check_export_name(
  self : Printer,
  id : @ast.NodeId,
  role : @ast.IdentifierRole,
) -> Unit raise @ast.AstError {
  if (self.tree.flags(id) & @ast.RECOVERED) != 0U {
    raise InvalidPayload
  }
  let kind = self.tree.kind(id)
  if kind == Identifier {
    if self.tree.identifier_role(id) != role {
      raise InvalidPayload
    }
  } else if kind != StringLiteral || role != Name {
    raise InvalidPayload
  }
}

///|
fn Printer::export_name(
  self : Printer,
  id : @ast.NodeId,
  role : @ast.IdentifierRole,
) -> Unit raise @ast.AstError {
  self.check_export_name(id, role)
  self.expression(id, 0)
}

///|
/// Print a direct specifier using Reference locals or source-backed names.
fn Printer::export_specifier(
  self : Printer,
  id : @ast.NodeId,
  from : Bool,
) -> Unit raise @ast.AstError {
  self.enter()
  if (self.tree.flags(id) & @ast.RECOVERED) != 0U {
    raise InvalidPayload
  }
  guard self.tree.data(id) is ExportSpecifier(origin, exported) else {
    raise InvalidPayload
  }
  self.comments_before(self.tree.span(id).start)
  ignore(self.type_only_module_modifier(id))
  self.check_export_name(exported, Name)
  self.export_name(origin, if from { Name } else { Reference })
  if self.tree.kind(origin) != self.tree.kind(exported) ||
    self.tree.span(origin) != self.tree.span(exported) {
    self.write(b" as ")
    self.export_name(exported, Name)
  }
  self.depth -= 1
}

///|
/// Keep declaration identity, default ASI, namespace/source fields and attributes.
fn Printer::export_statement(
  self : Printer,
  id : @ast.NodeId,
  ambient~ : Bool = false,
) -> Unit raise @ast.AstError {
  let end = self.tree.span(id).end
  match self.tree.data(id) {
    ExportDefaultDeclaration(child) => {
      self.write(b"export default ")
      self.comments_before(self.tree.span(child).start)
      if (self.tree.flags(child) & @ast.RECOVERED) != 0U {
        raise InvalidPayload
      }
      match self.tree.data(child) {
        FunctionDeclaration(name, types, parameters, return_type, body) => {
          self.enter()
          self.function(
            child,
            name,
            types,
            parameters,
            return_type,
            body,
            require_name=false,
          )
          self.depth -= 1
        }
        ClassDeclaration(name, heritage, body) => {
          self.enter()
          self.class_definition(name, heritage, body, require_name=false)
          self.depth -= 1
        }
        TypedClassDeclaration(name, _, heritage, _, body) => {
          self.enter()
          self.class_definition(
            name,
            heritage,
            body,
            require_name=false,
            typed=child,
          )
          self.depth -= 1
        }
        InterfaceDeclaration(_, _, _, _) | FunctionSignature(_, _, _, _) =>
          self.statement(child)
        _ => {
          if self.tree.kind(child)
            is (FunctionExpression | ClassExpression | TypedClassExpression) {
            self.grouped(child)
          } else {
            self.expression(child, 2)
          }
          self.comments_before(end)
          self.write(b";")
        }
      }
      self.comments_before(end)
    }
    ExportNamedDeclaration(declaration, specifiers, source, attributes) => {
      self.write(b"export ")
      ignore(self.type_only_module_modifier(id))
      if declaration is Present(child) {
        if specifiers.length() != 0 ||
          source is Present(_) ||
          attributes is (Present(_) | LegacyAssert(_)) {
          raise InvalidPayload
        }
        if !(self.tree.kind(child)
          is (VariableStatement
          | FunctionDeclaration
          | ClassDeclaration
          | TypedClassDeclaration
          | TypeAliasDeclaration
          | InterfaceDeclaration
          | FunctionSignature
          | EnumDeclaration
          | NamespaceDeclaration
          | ImportEqualsDeclaration
          | AmbientDeclaration)) {
          raise InvalidPayload
        }
        self.statement(child, ambient~, modules=true)
        self.comments_before(end)
      } else {
        if source is Absent && attributes is (Present(_) | LegacyAssert(_)) {
          raise InvalidPayload
        }
        self.write(b"{")
        if specifiers.length() > 0 && !self.compact {
          self.write(b" ")
        }
        for index in 0..<specifiers.length() {
          if index > 0 {
            self.write(if self.compact { b"," } else { b", " })
          }
          self.export_specifier(
            self.tree.list_at(specifiers, index),
            source is Present(_),
          )
        }
        if specifiers.length() > 0 && !self.compact {
          self.write(b" ")
        }
        self.write(b"}")
        if source is Present(child) {
          if self.tree.kind(child) != StringLiteral {
            raise InvalidPayload
          }
          self.comments_before(self.tree.span(child).start)
          self.write(b" from ")
          self.expression(child, 0)
        }
        self.module_attributes(attributes, end)
        self.comments_before(end)
        self.write(b";")
      }
    }
    ExportAllDeclaration(exported, source, attributes) => {
      if self.tree.kind(source) != StringLiteral {
        raise InvalidPayload
      }
      self.write(b"export ")
      ignore(self.type_only_module_modifier(id))
      self.write(b"*")
      if exported is Present(name) {
        self.write(b" as ")
        self.export_name(name, Name)
      }
      self.comments_before(self.tree.span(source).start)
      self.write(b" from ")
      self.expression(source, 0)
      self.module_attributes(attributes, end)
      self.comments_before(end)
      self.write(b";")
    }
    _ => raise InvalidPayload
  }
}
