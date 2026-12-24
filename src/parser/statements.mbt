///|
/// Parse a list item or a base Statement; list parsing owns progress recovery.
fn Context::statement(
  self : Context,
  declarations~ : Bool = true,
  directive~ : Bool = false,
  annex_function~ : Bool = false,
  resource_scope~ : Bool = true,
  modules~ : Bool = false,
  declaration_file~ : Bool = false,
  namespace_body~ : Bool = false,
  namespace_imports~ : Bool = false,
) -> Parsed raise {
  if self.starts_label() {
    return self.labeled_statement()
  }
  if self.current.kind.is_keyword() &&
    (self.current.flags & @lexer.HAS_ESCAPE) != 0U {
    return self.expression_statement()
  }
  if self.current.kind == KwLet && self.let_is_identifier() {
    return self.expression_statement()
  }
  if self.current.kind == KwImport {
    self.charge(1)
    if !(self.lookahead().kind is (LeftParen | Dot)) {
      let commonjs = self.source_type == CommonJs &&
        self.depth == 0 &&
        declarations
      return self.import_declaration(
        modules && (!namespace_body || namespace_imports),
        alias_allowed=modules || commonjs,
        external_alias_allowed=!namespace_body || namespace_imports,
      )
    }
  }
  if self.current.kind == KwExport {
    let commonjs = self.source_type == CommonJs &&
      self.depth == 0 &&
      declarations
    return self.export_declaration(
      modules,
      declaration_file~,
      equals_allowed=(modules && !namespace_body) ||
        namespace_imports ||
        commonjs,
      external_alias_allowed=!namespace_body || namespace_imports,
    )
  }
  if self.starts_ambient_declaration() {
    if !declarations {
      self.error(UnexpectedToken, self.current.span)
    }
    return self.ambient_declaration()
  }
  if self.starts_type_declaration() {
    if !declarations {
      self.error(UnexpectedToken, self.current.span)
    }
    return self.type_declaration()
  }
  if self.starts_enum_namespace() {
    if !declarations {
      self.error(UnexpectedToken, self.current.span)
    }
    return self.enum_or_namespace(declaration_file)
  }
  if self.starts_resource(for_head=false) {
    if !declarations {
      self.error(UnexpectedToken, self.current.span)
    }
    if !resource_scope {
      self.error(InvalidResourceScope, self.current.span)
    }
    return self.variables()
  }
  if self.starts_abstract_class() {
    if !declarations {
      self.error(UnexpectedToken, self.current.span)
    }
    return if declaration_file {
      self.ambient_class()
    } else {
      self.class_definition(declaration=true)
    }
  }
  if self.async_function_prefix() {
    if !declarations {
      self.error(UnexpectedToken, self.current.span)
    }
    return self.function(
      is_async=true,
      ambient=declaration_file,
      allow_signature=declarations,
    )
  }
  if !declarations &&
    (
      self.current.kind is (KwLet | KwConst | KwClass) ||
      (self.current.kind == KwFunction && (!annex_function || self.strict))
    ) {
    self.error(UnexpectedToken, self.current.span)
  }
  if !declarations &&
    annex_function &&
    !self.strict &&
    self.current.kind == KwFunction {
    self.charge(1)
    if self.lookahead().kind == Star {
      self.error(UnexpectedToken, self.current.span)
    }
  }
  match self.current.kind {
    KwVar | KwLet | KwConst =>
      self.variables(for_head=false, ambient=declaration_file)
    LeftBrace => self.block()
    KwFunction =>
      self.function(ambient=declaration_file, allow_signature=declarations)
    KwClass =>
      if declaration_file {
        self.ambient_class()
      } else {
        self.class_definition(declaration=true)
      }
    KwReturn => self.return_statement()
    KwIf => self.if_statement()
    KwWhile => self.while_statement()
    KwDo => self.do_while_statement()
    KwFor => self.for_statement()
    KwSwitch => self.switch_statement()
    KwTry => self.try_statement()
    KwWith => self.with_statement()
    KwThrow => self.throw_statement()
    KwBreak | KwContinue => self.jump_statement()
    KwDebugger => self.debugger_statement()
    Semicolon => {
      let token = self.current
      self.advance()
      {
        id: self.builder.empty_statement(token.span),
        start: token.span.start,
        end: token.span.end,
        facts: 0U,
      }
    }
    _ => self.expression_statement(directive~)
  }
}

///|
fn Context::expression_statement(
  self : Context,
  directive~ : Bool = false,
) -> Parsed raise {
  let token = self.current
  let expression = self.expression(1)
  let is_string = token.kind == StringLiteral &&
    (expression.facts & FACT_STRING_LITERAL) != 0U &&
    (expression.facts & FACT_GROUPED) == 0U
  let mut flags = 0U
  let mut facts = 0U
  if is_string {
    facts = FACT_STRING_LITERAL
    if directive {
      flags = @ast.DIRECTIVE
      let raw = self.scanner.source().slice(token.span).unwrap()
      if raw.length() == 12 {
        self.charge(12)
      }
      if raw == b"'use strict'" || raw == b"\"use strict\"" {
        flags = flags | @ast.USE_STRICT_DIRECTIVE
        facts = facts | FACT_USE_STRICT
      }
      if !self.strict && string_flags(token) != 0U {
        self.scratch_push(self.legacy_directives, token.span)
      }
    }
  }
  let end = self.semicolon(expression.end)
  let span : @source.Span = { start: expression.start, end, }
  {
    id: self.builder.expression_statement(expression.id, span, flags~),
    start: span.start,
    end: span.end,
    facts,
  }
}

///|
/// Parse a bounded block and recover its closing delimiter at EOF.
fn Context::block(self : Context, directives~ : Bool = false) -> Parsed raise {
  self.enter()
  let token = self.current
  self.advance()
  let items = self.statement_list(in_block=true, token.span.end, directives~)
  let mut end = items.end
  if self.current.kind == RightBrace {
    end = self.current.span.end
    self.advance()
  } else {
    ignore(self.expect(RightBrace, "'}'"))
    end = self.current.span.start
  }
  let span : @source.Span = { start: token.span.start, end, }
  let id = self.builder.block(items.body, span)
  self.leave()
  { id, start: span.start, end: span.end, facts: 0U, }
}

///|
/// CommonJS returns stop at a static block; nested functions rebuild permission.
fn Context::return_allowed(self : Context) -> Bool {
  self.functions > 0 ||
  (
    self.source_type == CommonJs &&
    self.class_initializer != Static &&
    !self.in_namespace
  )
}

///|
/// Enforce the return newline restriction and initial source-goal boundary.
fn Context::return_statement(self : Context) -> Parsed raise {
  let token = self.current
  if !self.return_allowed() {
    self.error(
      if self.class_initializer == Static {
        InvalidStaticReturn
      } else {
        UnsupportedSyntax
      },
      token.span,
    )
  }
  self.advance()
  let mut argument : @ast.NodeId? = None
  let mut end = token.span.end
  if !self.current.newline_before() &&
    self.current.kind != Semicolon &&
    self.current.kind != RightBrace &&
    self.current.kind != Eof {
    let expression = self.expression(1)
    argument = Some(expression.id)
    end = expression.end
  }
  end = self.semicolon(end)
  let span : @source.Span = { start: token.span.start, end, }
  {
    id: self.builder.return_statement(argument, span),
    start: span.start,
    end: span.end,
    facts: 0U,
  }
}
