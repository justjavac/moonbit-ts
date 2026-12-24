///|
/// Require a Block while retaining a following clause keyword for its owner.
fn Context::required_block(self : Context) -> Parsed raise {
  if self.current.kind == LeftBrace {
    self.block()
  } else {
    ignore(self.expect(LeftBrace, "'{'"))
    let start = self.current.span.start
    {
      id: self.builder.block(
        self.builder.list([]),
        { start, end: start, },
        flags=@ast.RECOVERED,
      ),
      start,
      end: start,
      facts: 0U,
    }
  }
}

///|
/// Parse ordered switch clauses with one default and caller-owned boundaries.
fn Context::switch_statement(self : Context) -> Parsed raise {
  self.enter()
  let start = self.current.span.start
  self.advance()
  let discriminant = self.condition()
  let mut end = discriminant.end
  let opened = self.expect(LeftBrace, "'{'")
  let base = self.scratch.length()
  let mut seen_default = false
  self.switches += 1
  if opened {
    for ;; {
      if self.current.kind is (RightBrace | Eof) {
        break
      }
      if !(self.current.kind is (KwCase | KwDefault)) ||
        (self.current.flags & @lexer.HAS_ESCAPE) != 0U {
        let token = self.current
        self.error(UnexpectedToken, token.span)
        self.advance()
        continue
      }
      let token = self.current
      let is_default = token.kind == KwDefault
      if is_default {
        if seen_default {
          self.error(DuplicateDefault, token.span)
        }
        seen_default = true
      }
      self.advance()
      let mut condition : @ast.NodeId? = None
      let mut clause_end = token.span.end
      if !is_default {
        let predicate = self.expression(1)
        condition = Some(predicate.id)
        clause_end = predicate.end
      }
      if self.current.kind == Colon {
        clause_end = self.current.span.end
      }
      ignore(self.expect(Colon, "':'"))
      let items = self.statement_list(in_block=true, clause_end, in_switch=true)
      clause_end = items.end
      let clause = self.builder.switch_case(condition, items.body, {
        start: token.span.start,
        end: clause_end,
      })
      self.scratch_push(self.scratch, clause)
      end = clause_end
    }
    if self.current.kind == RightBrace {
      end = self.current.span.end
      self.advance()
    } else {
      ignore(self.expect(RightBrace, "'}'"))
      end = self.current.span.start
    }
  }
  self.switches -= 1
  let cases = self.list(base)
  let id = self.builder.switch_statement(discriminant.id, cases, { start, end, })
  self.leave()
  { id, start, end, facts: 0U, }
}

///|
/// Parse an optional catch binding and its TypeScript annotation.
fn Context::catch_clause(self : Context) -> Parsed raise {
  let start = self.current.span.start
  self.advance()
  let mut parameter : @ast.NodeId? = None
  if self.current.kind == LeftParen {
    self.advance()
    let binding = self.binding_identifier(Var, for_head=false)
    let names = self.parameter_scratch.length()
    self.collect_parameter_names(binding.id)
    self.validate_parameter_names(
      names,
      duplicates=true,
      strict_names=false,
      duplicate_code=DuplicateBinding,
    )
    self.parameter_scratch.truncate(names)
    parameter = Some(
      if self.lang.is_typescript() &&
        self.optional_type_annotation() is Some(annotation) {
        let flags = (
            self.builder.flags(binding.id) | self.builder.flags(annotation)
          ) &
          @ast.RECOVERED
        self.builder.typed_parameter(
          binding.id,
          Some(annotation),
          None,
          { start: binding.start, end: self.builder.span(annotation).end, },
          flags~,
        )
      } else {
        binding.id
      },
    )
    ignore(self.expect(RightParen, "')'"))
  }
  let body = self.required_block()
  let id = self.builder.catch_clause(parameter, body.id, {
    start,
    end: body.end,
  })
  { id, start, end: body.end, facts: 0U, }
}

///|
/// Parse try, catch and finally in their prescribed order with owning recovery.
fn Context::try_statement(self : Context) -> Parsed raise {
  self.enter()
  let start = self.current.span.start
  self.advance()
  let block = self.required_block()
  let mut end = block.end
  let mut handler : @ast.NodeId? = None
  let mut finalizer : @ast.NodeId? = None
  if self.current.kind == KwCatch &&
    (self.current.flags & @lexer.HAS_ESCAPE) == 0U {
    let clause = self.catch_clause()
    handler = Some(clause.id)
    end = clause.end
  }
  if self.current.kind == KwFinally &&
    (self.current.flags & @lexer.HAS_ESCAPE) == 0U {
    self.advance()
    let body = self.required_block()
    finalizer = Some(body.id)
    end = body.end
  }
  let missing = handler is None && finalizer is None
  if missing || self.current.kind is (KwCatch | KwFinally) {
    self.error(InvalidTry, self.current.span)
  }
  let id = self.builder.try_statement(
    block.id,
    handler,
    finalizer,
    { start, end, },
    flags=if missing { @ast.RECOVERED } else { 0U },
  )
  self.leave()
  { id, start, end, facts: 0U, }
}

///|
/// Parse with's Expression and single Statement, checking the current strict goal.
fn Context::with_statement(self : Context) -> Parsed raise {
  self.enter()
  let start = self.current.span.start
  if self.strict {
    self.error(StrictWith, self.current.span)
  }
  self.advance()
  let object_node = self.condition()
  let body = self.required_statement()
  let end = object_node.end.max(body.end)
  let id = self.builder.with_statement(object_node.id, body.id, { start, end, })
  self.leave()
  { id, start, end, facts: 0U, }
}

///|
/// Enforce throw's no-LineTerminator restriction while leaving the next statement.
fn Context::throw_statement(self : Context) -> Parsed raise {
  let token = self.current
  self.advance()
  let mut end = token.span.end
  let argument = if self.current.newline_before() {
    self.error(LineTerminatorAfterThrow, self.current.span)
    self.builder.error_node({ start: end, end, })
  } else if self.current.kind
    is (Eof
    | RightBrace
    | Semicolon
    | KwCase
    | KwDefault
    | KwCatch
    | KwFinally
    | KwElse) {
    self.error(ExpectedExpression, self.current.span)
    let start = self.current.span.start
    self.builder.error_node({ start, end: start, })
  } else {
    let expression = self.expression(1)
    end = expression.end
    expression.id
  }
  end = self.semicolon(end)
  let id = self.builder.throw_statement(argument, {
    start: token.span.start,
    end,
  })
  { id, start: token.span.start, end, facts: 0U, }
}

///|
/// Complete debugger through the shared semicolon/ASI production.
fn Context::debugger_statement(self : Context) -> Parsed raise {
  let start = self.current.span.start
  let end = self.current.span.end
  self.advance()
  let end = self.semicolon(end)
  {
    id: self.builder.debugger_statement({ start, end, }),
    start,
    end,
    facts: 0U,
  }
}
