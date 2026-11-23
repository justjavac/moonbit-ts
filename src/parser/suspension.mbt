///|
/// Await belongs to UnaryExpression, independently of binding-name permissions.
fn Context::await_expression(self : Context) -> Parsed raise {
  self.enter()
  let token = self.current
  self.check_static_await(token.span)
  if (token.flags & @lexer.HAS_ESCAPE) != 0U {
    self.error(InvalidEscapedOperator, token.span)
  }
  self.advance()
  let operand = self.unary()
  let span : @source.Span = { start: token.span.start, end: operand.end, }
  if self.in_parameters {
    self.error(AwaitInParameters, span)
  }
  if (operand.facts & FACT_PRIVATE_NAME) != 0U {
    self.error(InvalidPrivateName, { start: operand.start, end: operand.end, })
  }
  let id = self.builder.await_expression(operand.id, span)
  self.leave()
  { id, start: span.start, end: span.end, facts: FACT_UNARY, }
}

///|
/// Decide the optional yield operand before entering its AssignmentExpression.
fn Context::yield_operand_starts(self : Context) -> Bool {
  self.identifier_allowed(self.current) ||
  (self.await_context && self.current.kind == KwAwait) ||
  self.current.kind
  is (KwYield
  | KwFunction
  | KwNew
  | KwImport
  | KwThis
  | KwSuper
  | KwTrue
  | KwFalse
  | KwNull
  | NumericLiteral
  | BigIntLiteral
  | StringLiteral
  | RegExpLiteral
  | Slash
  | SlashEquals
  | PrivateIdentifier
  | LeftParen
  | LeftBracket
  | LeftBrace
  | TemplateHead
  | NoSubstitutionTemplate) ||
  self.current.kind.unary_operator() is Some(_) ||
  self.current.kind.update_operator() is Some(_)
}

///|
/// Yield completes AssignmentExpression; a line terminator makes its operand absent.
fn Context::yield_expression(self : Context, allow_in~ : Bool) -> Parsed raise {
  self.enter()
  let token = self.current
  if (token.flags & @lexer.HAS_ESCAPE) != 0U {
    self.error(InvalidEscapedOperator, token.span)
  }
  self.advance()
  let delegate = !self.current.newline_before() && self.current.kind == Star
  if delegate {
    self.advance()
  }
  let mut end = token.span.end
  let argument = if delegate ||
    (!self.current.newline_before() && self.yield_operand_starts()) {
    let value = self.expression(2, allow_in~)
    end = value.end
    Some(value.id)
  } else {
    None
  }
  let span : @source.Span = { start: token.span.start, end, }
  if self.in_parameters {
    self.error(YieldInParameters, span)
  }
  let id = self.builder.yield_expression(argument, span, delegate~)
  self.leave()
  { id, start: span.start, end, facts: 0U, }
}
