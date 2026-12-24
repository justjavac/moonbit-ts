///|
/// `declare` is an ordinary identifier unless it prefixes a declaration.
fn Context::starts_ambient_declaration(self : Context) -> Bool raise ParseStop {
  if !self.lang.is_typescript() ||
    self.current.kind != KwDeclare ||
    (self.current.flags & @lexer.HAS_ESCAPE) != 0U {
    return false
  }
  self.charge(1)
  let next = self.lookahead()
  !next.newline_before() &&
  next.kind
  is (KwVar
  | KwLet
  | KwConst
  | KwFunction
  | KwAsync
  | KwClass
  | KwAbstract
  | KwType
  | KwInterface
  | KwEnum
  | KwNamespace
  | KwModule
  | KwGlobal)
}

///|
fn Context::ambient_declaration(self : Context) -> Parsed raise {
  self.enter()
  let before = self.diagnostics.length()
  let token = self.current
  self.advance()
  let child = match self.current.kind {
    KwEnum | KwNamespace | KwModule | KwGlobal => self.enum_or_namespace(true)
    KwConst if self.starts_enum_namespace() => self.enum_declaration()
    KwVar | KwLet | KwConst => self.variables(ambient=true)
    KwFunction => self.function(ambient=true)
    KwAsync if self.async_function_prefix() =>
      self.function(is_async=true, ambient=true)
    KwClass => self.ambient_class()
    KwAbstract if self.starts_abstract_class() => self.ambient_class()
    KwType | KwInterface => self.type_declaration()
    _ => {
      self.error(UnexpectedToken, self.current.span)
      let end = self.semicolon(self.module_tail(token.span.end))
      let span : @source.Span = { start: token.span.end, end, }
      Parsed::{
        id: self.builder.error_node(span),
        start: span.start,
        end,
        facts: 0U,
      }
    }
  }
  let span : @source.Span = { start: token.span.start, end: child.end, }
  let flags = if self.diagnostics.length() == before {
    0U
  } else {
    @ast.RECOVERED
  }
  let id = self.builder.ambient_declaration(child.id, span, flags~)
  self.leave()
  { id, start: span.start, end: span.end, facts: 0U, }
}

///|
/// Reject an implementation body within a currently supported ambient class.
fn Context::ambient_class(
  self : Context,
  default_export~ : Bool = false,
) -> Parsed raise {
  let declaration = self.class_definition(
    declaration=true,
    default_export~,
    ambient=true,
  )
  guard self.builder.data(declaration.id)
    is (ClassDeclaration(_, _, body) | TypedClassDeclaration(_, _, _, _, body)) &&
    self.builder.data(body) is ClassBody(members) else {
    raise @ast.AstError::InvalidPayload
  }
  for i in 0..<members.length() {
    self.charge(1)
    let element = self.builder.list_at(members, i)
    let runtime = match self.builder.data(element) {
      PropertyDefinition(_, None, _, _)
      | TypedPropertyDefinition(_, _, None, _, _)
      | TypeSignature(IndexSignature, _, _, _, _)
      | ErrorNode => false
      TypedMethodDefinition(_, fn_id, _, _, _) =>
        self.builder.kind(fn_id) != FunctionSignature
      _ => true
    }
    if runtime {
      self.error(UnexpectedToken, self.builder.span(element))
    }
  }
  declaration
}

///|
/// Bodyless signatures have no runtime default-parameter evaluation.
fn Context::validate_signature_parameters(
  self : Context,
  nodes : @ast.IndexRange,
) -> Unit raise {
  for i in 0..<nodes.length() {
    self.charge(1)
    let parameter = self.builder.list_at(nodes, i)
    let value = if self.builder.data(parameter) is ParameterProperty(value) {
      value
    } else {
      parameter
    }
    match self.builder.data(value) {
      AssignmentPattern(_, value) | TypedParameter(_, _, Some(value)) =>
        self.diagnostics.push(
          @diagnostics.Diagnostic(InvalidParameter, self.builder.span(value), parameters=[
            Text("a signature cannot have a parameter initializer"),
          ]),
        )
      _ => ()
    }
  }
}

///|
/// Admit literal values and source-level enum references in ambient consts.
fn Context::ambient_const_initializer(
  self : Context,
  id : @ast.NodeId,
) -> Bool raise {
  match self.builder.data(id) {
    StringLiteral(_)
    | NumericLiteral(_)
    | BigIntLiteral(_)
    | BooleanLiteral(_) => true
    UnaryExpression(value, Negate) =>
      self.builder.kind(value) is (NumericLiteral | BigIntLiteral)
    TemplateLiteral(quasis, substitutions) =>
      quasis.length() == 1 && substitutions.length() == 0
    MemberExpression(object, key, computed, false) => {
      if computed &&
        !(self.builder.kind(key) is (NumericLiteral | StringLiteral)) {
        return false
      }
      for id = object {
        self.charge(1)
        match self.builder.data(id) {
          Identifier(_) => break true
          MemberExpression(next, _, false, false) => continue next
          _ => break false
        }
      }
    }
    _ => false
  }
}

///|
/// Check top-level declaration-file statements before allowing file-wide erasure.
fn Context::declaration_file_item(
  self : Context,
  id : @ast.NodeId,
  namespace_body~ : Bool = false,
) -> Bool raise @ast.AstError {
  match self.builder.data(id) {
    TypeAliasDeclaration(_, _, _)
    | InterfaceDeclaration(_, _, _, _)
    | AmbientDeclaration(_)
    | EnumDeclaration(_, _)
    | NamespaceDeclaration(_, _, _)
    | ImportDeclaration(_, _, _)
    | ImportEqualsDeclaration(_, _)
    | ExportEqualsDeclaration(_)
    | ExportAllDeclaration(_, _, _)
    | ExportNamedDeclaration(Absent, _, _, _)
    | ErrorNode => true
    ExportNamedDeclaration(Present(child), _, _, _)
    | ExportDefaultDeclaration(child) =>
      self.builder.kind(child)
      is (TypeAliasDeclaration
      | InterfaceDeclaration
      | AmbientDeclaration
      | EnumDeclaration
      | NamespaceDeclaration
      | ImportEqualsDeclaration
      | FunctionSignature
      | VariableStatement
      | ClassDeclaration
      | TypedClassDeclaration
      | Identifier
      | ErrorNode)
    FunctionSignature(_, _, _, _)
    | VariableStatement(_, _)
    | ClassDeclaration(_, _, _)
    | TypedClassDeclaration(_, _, _, _, _)
    | EmptyStatement => namespace_body
    _ => false
  }
}

///|
/// Resolve only the adjacent overload group in the current grammar list.
fn Context::overload_item(
  self : Context,
  pending : @ast.NodeId?,
  item : @ast.NodeId,
) -> @ast.NodeId? raise {
  let item_kind = self.builder.kind(item)
  if pending is None &&
    !(item_kind
    is (FunctionSignature | ExportNamedDeclaration | ExportDefaultDeclaration)) {
    return None
  }
  let (current, current_export) = if item_kind is FunctionSignature {
    (item, 0)
  } else {
    self.overload_child(item)
  }
  let current_kind = self.builder.kind(current)
  if !(current_kind is (FunctionSignature | FunctionDeclaration)) {
    if pending is Some(previous) {
      let (previous_child, _) = self.overload_child(previous)
      guard self.builder.data(previous_child) is FunctionSignature(_, _, _, _) else {
        raise @ast.AstError::InvalidPayload
      }
      self.missing_overload_body(previous_child)
    }
    return None
  }
  let current_data = self.builder.data(current)
  if pending is Some(previous) {
    let (previous, previous_export) = self.overload_child(previous)
    guard self.builder.data(previous)
      is FunctionSignature(previous_name, _, _, _) else {
      raise @ast.AstError::InvalidPayload
    }
    let current_name = match current_data {
      FunctionSignature(name, _, _, _)
      | FunctionDeclaration(name, _, _, _, _) => name
      _ => {
        self.missing_overload_body(previous)
        return None
      }
    }
    if current_export != previous_export ||
      !self.same_overload_name(previous_name, current_name) {
      self.missing_overload_body(previous)
    }
  }
  if current_data is FunctionSignature(_, _, _, _) &&
    (self.builder.flags(current) & @ast.RECOVERED) == 0U {
    Some(item)
  } else {
    None
  }
}

///|
fn Context::overload_child(
  self : Context,
  item : @ast.NodeId,
) -> (@ast.NodeId, Int32) raise @ast.AstError {
  match self.builder.data(item) {
    ExportNamedDeclaration(Present(child), _, _, _) => (child, 1)
    ExportDefaultDeclaration(child) => (child, 2)
    _ => (item, 0)
  }
}

///|
fn Context::missing_overload_body(
  self : Context,
  item : @ast.NodeId,
) -> Unit raise @ast.AstError {
  let (id, _) = self.overload_child(item)
  let span = self.builder.span(id)
  self.diagnostics.push(
    @diagnostics.Diagnostic(ExpectedToken, span, parameters=[
      Text("a matching function implementation"),
    ]),
  )
}

///|
fn Context::same_overload_name(
  self : Context,
  previous : @ast.NodeId?,
  current : @ast.NodeId?,
) -> Bool raise {
  match (previous, current) {
    (None, None) => true
    (Some(previous), Some(current)) => {
      let source = self.scanner.source()
      let left = self.builder.span(previous)
      let right = self.builder.span(current)
      let left_raw = source.slice(left).unwrap()
      let right_raw = source.slice(right).unwrap()
      self.charge(left_raw.length())
      self.charge(right_raw.length())
      if left_raw == right_raw {
        return true
      }
      let left_escaped = left_raw.iter().any(byte => byte == b'\\')
      let right_escaped = right_raw.iter().any(byte => byte == b'\\')
      if !left_escaped && !right_escaped {
        return false
      }
      self.label_matches(
        { span: left, escaped: left_escaped, iteration: false, },
        {
          kind: Identifier,
          span: right,
          flags: if right_escaped {
            @lexer.HAS_ESCAPE
          } else {
            0U
          },
        },
      )
    }
    _ => false
  }
}
