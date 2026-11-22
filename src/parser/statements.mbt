///|
/// Parse a list item or a base Statement; list parsing owns progress recovery.
fn Context::statement(
  self : Context,
  declarations~ : Bool = true,
  directive~ : Bool = false,
  annex_function~ : Bool = false,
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
  if !declarations &&
    (
      self.current.kind is (KwLet | KwConst) ||
      (self.current.kind == KwFunction && (!annex_function || self.strict))
    ) {
    self.error(UnexpectedToken, self.current.span)
  }
  match self.current.kind {
    KwVar | KwLet | KwConst => self.variables(for_head=false)
    LeftBrace => self.block()
    KwFunction => self.function()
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
        self.legacy_directives.push(token.span)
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
/// Parse simple function declarations, parameters and return statements.
fn Context::function(self : Context) -> Parsed raise {
  let strict_before = self.strict
  let parameter_base = self.parameter_scratch.length()
  let token = self.current
  self.advance()
  let name_token = self.current
  let has_name = self.identifier_allowed(name_token)
  let name = if self.identifier_allowed(self.current) {
    let name = self.builder.identifier(self.current.span, role=Binding)
    self.advance()
    Some(name)
  } else {
    self.error(UnexpectedToken, self.current.span)
    None
  }
  ignore(self.expect(LeftParen, "'('"))
  let base = self.scratch.length()
  for ;; {
    if self.current.kind == RightParen ||
      self.current.kind == Eof ||
      self.current.kind == LeftBrace {
      break
    }
    if self.identifier_allowed(self.current) {
      self.parameter_scratch.push(self.current)
      self.scratch.push(
        self.builder.identifier(self.current.span, role=Binding),
      )
      self.advance()
    } else {
      self.error(UnexpectedToken, self.current.span)
      self.advance()
    }
    if self.current.kind != Comma {
      break
    }
    self.advance()
  }
  let parameters = self.list(base)
  ignore(self.expect(RightParen, "')'"))
  let loops = self.loops
  let switches = self.switches
  let label_base = self.label_base
  self.loops = 0
  self.switches = 0
  self.label_base = self.labels.length()
  self.functions += 1
  let body = if self.current.kind == LeftBrace {
    self.block(directives=true)
  } else {
    self.error(UnexpectedToken, self.current.span)
    let span : @source.Span = {
      start: self.current.span.start,
      end: self.current.span.start,
    }
    {
      id: self.builder.block(self.builder.list([]), span),
      start: span.start,
      end: span.end,
      facts: 0U,
    }
  }
  self.functions -= 1
  if self.strict {
    if has_name {
      self.strict_binding_name(name_token)
    }
    for index in parameter_base..<self.parameter_scratch.length() {
      let parameter = self.parameter_scratch[index]
      self.strict_binding_name(parameter)
      for previous in parameter_base..<index {
        let first = self.parameter_scratch[previous]
        if self.label_matches(
            {
              span: first.span,
              escaped: (first.flags & @lexer.HAS_ESCAPE) != 0U,
              iteration: false,
            },
            parameter,
          ) {
          self.error(DuplicateParameter, parameter.span)
          break
        }
      }
    }
  }
  self.parameter_scratch.truncate(parameter_base)
  self.strict = strict_before
  self.loops = loops
  self.switches = switches
  self.label_base = label_base
  let span : @source.Span = { start: token.span.start, end: body.end, }
  {
    id: self.builder.function_declaration(name, parameters, body.id, span),
    start: span.start,
    end: span.end,
    facts: 0U,
  }
}

///|
/// Enforce the return newline restriction and initial source-goal boundary.
fn Context::return_statement(self : Context) -> Parsed raise {
  let token = self.current
  if self.functions == 0 && self.source_type != CommonJs {
    self.error(UnsupportedSyntax, token.span)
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
