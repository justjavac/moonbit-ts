///|
/// Consume structural from once, recovering escaped keywords without losing source.
fn Context::export_from(self : Context) -> Unit raise {
  if !self.expect(KwFrom, "'from'") && self.current.kind == KwFrom {
    self.advance()
  }
}

///|
/// Parse static exports only with the statement-list owner's explicit permission.
fn Context::export_declaration(self : Context, allowed : Bool) -> Parsed raise {
  self.enter()
  let before = self.diagnostics.length()
  let keyword = self.current
  if !allowed {
    self.error(InvalidModuleContext, keyword.span)
  }
  self.advance()
  let value = if self.current.kind == KwDefault {
    if !self.expect(KwDefault, "'default'") {
      self.advance()
    }
    let child = if self.current.kind == KwFunction {
      self.function(default_export=true)
    } else if self.async_function_prefix() {
      self.function(is_async=true, default_export=true)
    } else if self.current.kind == KwClass {
      self.class_definition(declaration=true, default_export=true)
    } else if self.current.newline_before() &&
      module_recovery_anchor(self.current.kind) &&
      !self.export_default_import_prefix() {
      self.error(ExpectedExpression, self.current.span)
      let start = self.current.span.start
      Parsed::{
        id: self.builder.error_node({ start, end: start, }),
        start,
        end: start,
        facts: 0U,
      }
    } else {
      self.expression(2)
    }
    let end = if self.builder.kind(child.id)
      is (FunctionDeclaration | ClassDeclaration) {
      child.end
    } else {
      self.semicolon(child.end)
    }
    let span : @source.Span = { start: keyword.span.start, end, }
    let flags = if self.diagnostics.length() == before {
      0U
    } else {
      @ast.RECOVERED
    }
    Parsed::{
      id: self.builder.export_default_declaration(child.id, span, flags~),
      start: span.start,
      end,
      facts: 0U,
    }
  } else if self.current.kind == Star {
    self.export_all(keyword.span.start, before)
  } else if self.current.kind == LeftBrace {
    self.export_named_clause(keyword.span.start, before)
  } else {
    let child = if self.current.kind is (KwVar | KwLet | KwConst) {
      self.variables()
    } else if self.current.kind == KwFunction {
      self.function()
    } else if self.async_function_prefix() {
      self.function(is_async=true)
    } else if self.current.kind == KwClass {
      self.class_definition(declaration=true)
    } else {
      let start = self.current.span.start
      self.error(InvalidExportDeclaration, self.current.span)
      let end = self.semicolon(self.module_tail(start))
      Parsed::{
        id: self.builder.error_node({ start, end, }),
        start,
        end,
        facts: 0U,
      }
    }
    let span : @source.Span = { start: keyword.span.start, end: child.end, }
    let flags = if self.diagnostics.length() == before {
      0U
    } else {
      @ast.RECOVERED
    }
    let empty = self.builder.list([])
    Parsed::{
      id: self.builder.export_named_declaration(
        empty,
        span,
        declaration=Present(child.id),
        source=Absent,
        attributes=Absent,
        flags~,
      ),
      start: span.start,
      end: span.end,
      facts: 0U,
    }
  }
  self.leave()
  value
}

///|
/// Keep star source/name/attributes inline while reusing the standard with parser.
fn Context::export_all(
  self : Context,
  start : Int32,
  before : Int32,
) -> Parsed raise {
  self.advance()
  let exported : @ast.NodeSlot = if self.current.kind == KwAs {
    if !self.expect(KwAs, "'as'") {
      self.advance()
    }
    Present(self.export_name(star=true).id)
  } else {
    Absent
  }
  self.export_from()
  let source = self.module_source()
  let attributes = self.module_attributes(source.end)
  let end = self.semicolon(attributes.end)
  let flags = if self.diagnostics.length() == before {
    0U
  } else {
    @ast.RECOVERED
  }
  let id = self.builder.export_all_declaration(
    source.id,
    { start, end, },
    exported~,
    attributes=attributes.attributes,
    flags~,
  )
  { id, start, end, facts: 0U, }
}

///|
/// Consume a local name token before knowing whether it names a reexport or reference.
fn Context::export_local_token(self : Context) -> @lexer.Token raise {
  let token = self.current
  if token.kind == StringLiteral || token.kind.is_identifier_name() {
    if token.kind == StringLiteral {
      self.module_export_string(token)
    }
    self.advance()
  } else {
    self.diagnostics.push(
      @diagnostics.Diagnostic(ExpectedToken, token.span, parameters=[
        Text("an identifier or string literal"),
      ]),
    )
    if !(token.kind
      is (Eof | Comma | Semicolon | RightBrace | RightParen | RightBracket)) {
      self.advance()
    }
  }
  token
}

///|
/// Materialize a scanned token once with its final role and original byte span.
fn Context::export_token_node(
  self : Context,
  token : @lexer.Token,
  role : @ast.IdentifierRole,
  cloned_string : Bool,
) -> @ast.NodeId raise {
  if token.kind == StringLiteral {
    if cloned_string {
      self.builder.string_literal(token.span, flags=string_flags(token))
    } else {
      self.literal(token)
    }
  } else if token.kind.is_identifier_name() {
    self.builder.identifier(token.span, role~)
  } else {
    let missing = token.kind
      is (Eof | Comma | Semicolon | RightBrace | RightParen | RightBracket)
    self.builder.error_node({
      start: token.span.start,
      end: if missing {
        token.span.start
      } else {
        token.span.end
      },
    })
  }
}

///|
/// Delay local/specifier nodes until from presence is known, reusing existing scratch.
fn Context::export_named_clause(
  self : Context,
  start : Int32,
  before : Int32,
) -> Parsed raise {
  let opening = self.current
  self.advance()
  let base = self.scratch.length()
  let names = self.parameter_scratch.length()
  let mut end = opening.span.end
  for ;; {
    if self.current.kind
      is (Eof | RightBrace | Semicolon | RightParen | RightBracket) {
      break
    }
    if self.current.newline_before() &&
      module_recovery_anchor(self.current.kind) {
      self.charge(1)
      if !(self.scanner.peek().kind is (KwAs | Comma | RightBrace)) {
        break
      }
    }
    let position = self.current.span.start
    let origin = self.export_local_token()
    self.parameter_scratch.push(origin)
    let exported = if self.current.kind == KwAs {
      if !self.expect(KwAs, "'as'") {
        self.advance()
      }
      self.export_name(star=false)
    } else {
      let id = self.export_token_node(origin, Name, false)
      let span = self.builder.span(id)
      Parsed::{ id, start: span.start, end: span.end, facts: 0U, }
    }
    self.scratch.push(exported.id)
    end = exported.end.max(origin.span.end)
    if self.current.kind == Comma {
      self.advance()
      continue
    }
    if self.current.kind
      is (Eof | RightBrace | Semicolon | RightParen | RightBracket) {
      break
    }
    ignore(self.expect(Comma, "','"))
    if self.current.kind == KwFrom {
      self.charge(1)
      if self.scanner.peek().kind == StringLiteral {
        break
      }
    }
    if self.current.newline_before() &&
      module_recovery_anchor(self.current.kind) {
      break
    }
    if self.current.span.start == position {
      self.advance()
    }
  }
  if self.current.kind == RightBrace {
    end = self.current.span.end
    self.advance()
  } else {
    ignore(self.expect(RightBrace, "'}'"))
  }
  let source : @ast.NodeSlot = if self.current.kind == KwFrom {
    self.export_from()
    let source = self.module_source()
    end = source.end
    Present(source.id)
  } else {
    Absent
  }
  for index in 0..<(self.parameter_scratch.length() - names) {
    let token = self.parameter_scratch[names + index]
    let exported = self.scratch[base + index]
    let exported_span = self.builder.span(exported)
    let role : @ast.IdentifierRole = if source is Present(_) {
      Name
    } else {
      Reference
    }
    if source is Absent {
      let properties = token.kind.properties()
      if token.kind == StringLiteral ||
        (
          properties &
          (
            @lexer.CATEGORY_RESERVED |
            @lexer.CATEGORY_STRICT |
            @lexer.CATEGORY_AWAIT_CONTEXT
          )
        ) !=
        0U {
        self.error(InvalidExportReference, token.span)
      }
    }
    let origin = self.export_token_node(
      token,
      role,
      token.span == exported_span,
    )
    let flags = if self.diagnostics.length() == before {
      0U
    } else {
      @ast.RECOVERED
    }
    self.scratch[base + index] = self.builder.export_specifier(
      origin,
      exported,
      { start: token.span.start, end: exported_span.end.max(token.span.end), },
      flags~,
    )
  }
  self.parameter_scratch.truncate(names)
  let specifiers = self.list(base)
  let attributes : @ast.ImportAttributes = if source is Present(_) {
    let value = self.module_attributes(end)
    end = value.end
    value.attributes
  } else {
    if self.starts_module_attributes() {
      self.error(InvalidExportAttributes, self.current.span)
      end = self.module_tail(self.current.span.start)
    }
    Absent
  }
  end = self.semicolon(end)
  let flags = if self.diagnostics.length() == before {
    0U
  } else {
    @ast.RECOVERED
  }
  let id = self.builder.export_named_declaration(
    specifiers,
    { start, end, },
    declaration=Absent,
    source~,
    attributes~,
    flags~,
  )
  { id, start, end, facts: 0U, }
}

///|
/// Keep valid import expressions across default's line break while retaining statements.
fn Context::export_default_import_prefix(self : Context) -> Bool raise {
  if self.current.kind != KwImport {
    return false
  }
  self.charge(1)
  self.scanner.peek().kind is (LeftParen | Dot)
}

///|
/// Recover a missing export name without consuming a later statement's first token.
fn Context::export_name(self : Context, star~ : Bool) -> Parsed raise {
  let token = self.current
  if token.newline_before() && module_recovery_anchor(token.kind) {
    self.charge(1)
    let next = self.scanner.peek().kind
    let continuation = if star {
      next == KwFrom
    } else {
      next is (Comma | RightBrace)
    }
    if !continuation {
      self.diagnostics.push(
        @diagnostics.Diagnostic(ExpectedToken, token.span, parameters=[
          Text("an identifier or string literal"),
        ]),
      )
      let span : @source.Span = {
        start: token.span.start,
        end: token.span.start,
      }
      return {
        id: self.builder.error_node(span),
        start: span.start,
        end: span.end,
        facts: 0U,
      }
    }
  }
  self.module_name()
}
