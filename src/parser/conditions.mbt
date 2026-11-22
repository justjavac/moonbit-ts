///|
/// Leave a missing body token to the enclosing clause or block owner.
fn Context::required_statement(
  self : Context,
  annex_function~ : Bool = false,
) -> Parsed raise {
  if self.current.kind
    is (Eof | RightBrace | KwElse | KwCase | KwDefault | KwCatch | KwFinally) {
    let start = self.current.span.start
    let span : @source.Span = { start, end: start, }
    self.diagnostics.push(
      @diagnostics.Diagnostic(ExpectedToken, self.current.span, parameters=[
        Text("a statement"),
      ]),
    )
    { id: self.builder.error_node(span), start, end: start, facts: 0U, }
  } else {
    self.statement(declarations=false, annex_function~)
  }
}

///|
/// Consume a required closing parenthesis and retain its source endpoint.
fn Context::closing_paren(
  self : Context,
  previous_end : Int32,
) -> Int32 raise ParseStop {
  if self.current.kind == RightParen {
    let end = self.current.span.end
    self.advance()
    end
  } else {
    ignore(self.expect(RightParen, "')'"))
    previous_end
  }
}

///|
/// Parse the required condition delimiters separately from the Expression node.
fn Context::condition(self : Context) -> Parsed raise {
  ignore(self.expect(LeftParen, "'('"))
  let predicate = self.expression(1)
  {
    id: predicate.id,
    start: predicate.start,
    end: self.closing_paren(predicate.end),
    facts: 0U,
  }
}

///|
/// Parse if/else greedily so else binds to the nearest pending if.
fn Context::if_statement(self : Context) -> Parsed raise {
  self.enter()
  let start = self.current.span.start
  self.advance()
  let predicate = self.condition()
  let consequent = self.required_statement(annex_function=true)
  let mut end = predicate.end.max(consequent.end)
  let mut alternate : @ast.NodeId? = None
  if self.current.kind == KwElse {
    ignore(self.expect(KwElse, "'else'"))
    let body = self.required_statement(annex_function=true)
    alternate = Some(body.id)
    end = end.max(body.end)
  }
  let id = self.builder.if_statement(predicate.id, consequent.id, alternate, {
    start,
    end,
  })
  self.leave()
  { id, start, end, facts: 0U, }
}

///|
/// Parse while and a single Statement body under the shared depth budget.
fn Context::while_statement(self : Context) -> Parsed raise {
  self.enter()
  let start = self.current.span.start
  self.advance()
  let predicate = self.condition()
  self.loops += 1
  let body = self.required_statement()
  self.loops -= 1
  let end = predicate.end.max(body.end)
  let id = self.builder.while_statement(predicate.id, body.id, { start, end, })
  self.leave()
  { id, start, end, facts: 0U, }
}

///|
/// Complete do/while with its special same-line semicolon insertion rule.
fn Context::do_while_statement(self : Context) -> Parsed raise {
  self.enter()
  let start = self.current.span.start
  self.advance()
  self.loops += 1
  let body = self.required_statement()
  self.loops -= 1
  let predicate = if self.expect(KwWhile, "'while'") {
    self.condition()
  } else {
    let start = self.current.span.start
    Parsed::{
      id: self.builder.error_node({ start, end: start, }),
      start,
      end: start,
      facts: 0U,
    }
  }
  let mut end = body.end.max(predicate.end)
  if self.current.kind == Semicolon {
    end = self.current.span.end
    self.advance()
  }
  let id = self.builder.do_while_statement(body.id, predicate.id, {
    start,
    end,
  })
  self.leave()
  { id, start, end, facts: 0U, }
}
