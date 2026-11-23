///|
/// Check declaration count/init facts after the loop production is known.
fn Context::for_declaration_check(
  self : Context,
  head : Parsed,
  is_in~ : Bool,
) -> Unit {
  let facts = head.facts
  let annex_b = is_in &&
    !self.strict &&
    (facts & FACT_DECL_VAR) != 0U &&
    (facts & FACT_DECL_SIMPLE) != 0U &&
    (facts & FACT_DECL_MULTIPLE) == 0U
  if (facts & FACT_DECL_MULTIPLE) != 0U ||
    (is_in && (facts & FACT_DECL_RESOURCE) != 0U) ||
    ((facts & FACT_DECL_INITIALIZED) != 0U && !annex_b) {
    self.error(InvalidForHead, { start: head.start, end: head.end, })
  }
}

///|
/// Parse for/in/of and classic for without allocating optional Parsed boxes.
fn Context::for_statement(self : Context) -> Parsed raise {
  self.enter()
  let start = self.current.span.start
  self.advance()
  let is_await = self.current.kind == KwAwait
  if is_await {
    self.check_static_await(self.current.span)
    if !self.await_context {
      self.error(InvalidForHead, self.current.span)
    }
    if (self.current.flags & @lexer.HAS_ESCAPE) != 0U {
      self.error(InvalidEscapedOperator, self.current.span)
    }
    self.advance()
  }
  let mut end = self.current.span.end
  ignore(self.expect(LeftParen, "'('"))
  let first = self.current
  let mut has_head = false
  let mut head = Parsed::{
    id: @ast.NodeId::from_index(0).unwrap(),
    start: first.span.start,
    end: first.span.start,
    facts: 0U,
  }
  if self.current.kind != Semicolon {
    let declaration = (self.current.flags & @lexer.HAS_ESCAPE) == 0U &&
      (
        self.current.kind is (KwVar | KwConst) ||
        (self.current.kind == KwLet && !self.let_is_identifier())
      )
    head = if declaration || self.starts_resource(for_head=true) {
      self.variables(for_head=true)
    } else {
      self.expression(1, allow_in=false)
    }
    has_head = true
    end = head.end
  }
  if has_head && self.current.kind is (KwIn | KwOf) {
    let separator = self.current
    let is_in = separator.kind == KwIn
    if (separator.flags & @lexer.HAS_ESCAPE) != 0U {
      self.error(InvalidEscapedOperator, separator.span)
    }
    if (head.facts & FACT_DECLARATION) != 0U {
      self.for_declaration_check(head, is_in~)
    } else {
      if (head.facts & FACT_PATTERN_COVER) != 0U {
        self.to_pattern(head.id, binding=false, allow_default=false)
        head = { ..head, facts: FACT_ASSIGNABLE, }
      }
      self.check_target(head)
      if !is_in &&
        (first.flags & @lexer.HAS_ESCAPE) == 0U &&
        (
          first.kind == KwLet ||
          (
            !is_await &&
            first.kind == KwAsync &&
            (head.facts & FACT_IDENTIFIER) != 0U
          )
        ) {
        self.error(InvalidForHead, { start: head.start, end: head.end, })
      }
    }
    if is_in && is_await {
      self.error(InvalidForHead, separator.span)
    }
    self.advance()
    let right = self.expression(if is_in { 1 } else { 2 })
    end = self.closing_paren(right.end)
    self.loops += 1
    let body = self.required_statement()
    self.loops -= 1
    end = end.max(body.end)
    let span : @source.Span = { start, end, }
    let id = if is_in {
      self.builder.for_in_statement(head.id, right.id, body.id, span)
    } else {
      self.builder.for_of_statement(head.id, right.id, body.id, span, is_await~)
    }
    self.leave()
    return { id, start, end, facts: 0U, }
  }
  if has_head && (head.facts & FACT_DECL_MISSING_INITIALIZER) != 0U {
    self.error(MissingInitializer, { start: head.start, end: head.end, })
  }
  if is_await {
    self.error(InvalidForHead, self.current.span)
  }
  ignore(self.expect(Semicolon, "';'"))
  let mut predicate : @ast.NodeId? = None
  if !(self.current.kind is (Semicolon | RightParen | Eof | RightBrace)) {
    let expression = self.expression(1)
    predicate = Some(expression.id)
    end = expression.end
  }
  ignore(self.expect(Semicolon, "';'"))
  let mut update : @ast.NodeId? = None
  if !(self.current.kind is (RightParen | Eof | RightBrace)) {
    let expression = self.expression(1)
    update = Some(expression.id)
    end = expression.end
  }
  end = self.closing_paren(end)
  self.loops += 1
  let body = self.required_statement()
  self.loops -= 1
  end = end.max(body.end)
  let id = self.builder.for_statement(
    if has_head {
      Some(head.id)
    } else {
      None
    },
    predicate,
    update,
    body.id,
    { start, end, },
  )
  self.leave()
  { id, start, end, facts: 0U, }
}
