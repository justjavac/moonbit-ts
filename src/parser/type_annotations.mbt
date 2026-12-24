///|
/// Contextual primitive keywords become type names when followed by a dot.
fn primitive_type_keyword(kind : @lexer.TokenKind) -> @ast.TypeKeyword? {
  match kind {
    KwAny => Some(Any)
    KwUnknown => Some(Unknown)
    KwNever => Some(Never)
    KwUndefined => Some(Undefined)
    KwBoolean => Some(Boolean)
    KwNumber => Some(Number)
    KwBigInt => Some(BigInt)
    KwString => Some(String)
    KwSymbol => Some(Symbol)
    KwObject => Some(Object)
    _ => None
  }
}

///|
fn Context::type_keyword(
  self : Context,
  keyword : @ast.TypeKeyword,
) -> (@ast.NodeId, Int32) raise {
  let token = self.current
  if (token.flags & @lexer.HAS_ESCAPE) != 0U {
    self.error(InvalidIdentifierEscape, token.span)
  }
  self.advance()
  (self.builder.keyword_type(keyword, token.span), token.span.end)
}

///|
/// Leave the current delimiter available to the enclosing declaration.
fn Context::missing_type(
  self : Context,
  anchor : Int32,
  expected : String,
  at_insertion~ : Bool = false,
) -> @ast.NodeId raise @ast.AstError {
  let insertion : @source.Span = { start: anchor, end: anchor, }
  self.diagnostics.push(
    @diagnostics.Diagnostic(
      ExpectedToken,
      if at_insertion {
        insertion
      } else {
        self.current.span
      },
      parameters=[Text(expected)],
    ),
  )
  self.builder.error_node(insertion)
}

///|
/// Read the supported annotation forms using the same work and node budgets as JS.
fn Context::basic_type_annotation(
  self : Context,
  anchor : Int32,
) -> (@ast.NodeId, Int32) raise {
  let first = self.current
  match first.kind {
    KwVoid => return self.type_keyword(Void)
    KwNull => return self.type_keyword(Null)
    KwThis => return self.type_keyword(This)
    _ => ()
  }
  if primitive_type_keyword(first.kind) is Some(keyword) &&
    self.lookahead().kind != Dot {
    return self.type_keyword(keyword)
  }
  if !first.kind.is_identifier_name() ||
    first.kind
    is (KwTypeof
    | KwImport
    | KwNew
    | KwKeyof
    | KwUnique
    | KwReadonly
    | KwInfer
    | KwTrue
    | KwFalse
    | KwFunction) {
    return (self.missing_type(anchor, "a type"), anchor)
  }
  self.named_type(first, query=false)
}

///|
fn Context::type_query(self : Context) -> (@ast.NodeId, Int32) raise {
  let prefix = self.current
  self.advance()
  if !self.current.kind.is_identifier_name() || self.current.kind == KwImport {
    let end = prefix.span.end
    let name = self.missing_type(end, "a value name")
    return (
      self.builder.type_query(
        name,
        { start: prefix.span.start, end, },
        flags=@ast.RECOVERED,
      ),
      end,
    )
  }
  self.named_type(prefix, query=true)
}

///|
fn Context::named_type(
  self : Context,
  first : @lexer.Token,
  query~ : Bool,
) -> (@ast.NodeId, Int32) raise {
  let (name, name_end, name_flags) = self.type_entity_name()
  let mut end = name_end
  let mut flags = name_flags
  let arguments = if flags == 0U && self.type_arguments_start() {
    let (arguments, arguments_end, arguments_flags) = self.type_arguments()
    end = arguments_end
    flags = @ast.TYPE_ARGUMENTS_PRESENT | arguments_flags
    arguments
  } else {
    @ast.IndexRange::checked(0, 0, 0).unwrap()
  }
  let span : @source.Span = { start: first.span.start, end, }
  let id = if query {
    self.builder.type_query(name, span, arguments~, flags~)
  } else {
    self.builder.type_reference(name, span, arguments~, flags~)
  }
  (id, end)
}

///|
fn Context::type_entity_name(
  self : Context,
) -> (@ast.NodeId, Int32, UInt32) raise {
  let name_start = self.current.span
  self.advance()
  let mut name = self.builder.identifier(name_start, role=Reference)
  let mut end = name_start.end
  let mut flags = 0U
  while self.current.kind == Dot {
    end = self.current.span.end
    self.advance()
    let part = self.current
    let is_name = part.kind.is_identifier_name()
    let crosses_statement = is_name &&
      part.newline_before() &&
      self.type_name_crosses_statement()
    let right = if is_name && !crosses_statement {
      self.advance()
      end = part.span.end
      self.builder.identifier(part.span, role=Name)
    } else {
      flags = @ast.RECOVERED
      self.missing_type(end, "a type name", at_insertion=crosses_statement)
    }
    name = self.builder.qualified_type_name(
      name,
      right,
      { start: name_start.start, end, },
      flags~,
    )
    if flags != 0U {
      break
    }
  }
  (name, end, flags)
}

///|
/// A new-line name followed by another name starts the next statement.
fn Context::type_name_crosses_statement(self : Context) -> Bool raise ParseStop {
  let next = self.lookahead()
  next.kind.is_identifier_name() && !next.newline_before()
}
