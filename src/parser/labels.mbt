///|
/// Peek only an IdentifierName candidate; cached tokens and work remain owned.
fn Context::starts_label(self : Context) -> Bool raise ParseStop {
  if !self.identifier_allowed(self.current) {
    return false
  }
  self.charge(1)
  self.lookahead().kind == Colon
}

///|
/// Compare labels by canonical spelling, decoding only escaped candidates.
fn Context::label_matches(
  self : Context,
  frame : LabelFrame,
  target : @lexer.Token,
) -> Bool raise {
  let source = self.scanner.source()
  let left = source.slice(frame.span).unwrap()
  let right = source.slice(target.span).unwrap()
  self.charge(left.length())
  self.charge(right.length())
  if !frame.escaped && (target.flags & @lexer.HAS_ESCAPE) == 0U {
    left == right
  } else {
    let name : @lexer.Token = {
      kind: Identifier,
      flags: if frame.escaped {
        @lexer.HAS_ESCAPE
      } else {
        0U
      },
      span: frame.span,
    }
    (name.identifier_text(source) == target.identifier_text(source)) catch {
      _ => false
    }
  }
}

///|
/// Collect contiguous labels before classifying their final Statement body.
fn Context::labeled_statement(self : Context) -> Parsed raise {
  let base = self.labels.length()
  let scratch = self.scratch.length()
  for ;; {
    self.enter()
    let token = self.current
    for index in self.label_base..<self.labels.length() {
      if self.label_matches(self.labels[index], token) {
        self.error(DuplicateLabel, token.span)
        break
      }
    }
    self.scratch_push(
      self.scratch,
      self.builder.identifier(token.span, role=Name),
    )
    self.scratch_push(self.labels, {
      span: token.span,
      escaped: (token.flags & @lexer.HAS_ESCAPE) != 0U,
      iteration: false,
    })
    self.advance()
    ignore(self.expect(Colon, "':'"))
    if !self.starts_label() {
      break
    }
  }
  let iteration = (self.current.flags & @lexer.HAS_ESCAPE) == 0U &&
    self.current.kind is (KwWhile | KwDo | KwFor)
  for index in base..<self.labels.length() {
    self.labels[index] = { ..self.labels[index], iteration, }
  }
  let body = self.required_statement(annex_function=true)
  let mut id = body.id
  let mut start = body.start
  for index = self.labels.length() - 1; index >= base; index = index - 1 {
    start = self.labels[index].span.start
    id = self.builder.labeled_statement(
      self.scratch[scratch + index - base],
      id,
      { start, end: body.end, },
    )
    self.leave()
  }
  self.labels.truncate(base)
  self.scratch.truncate(scratch)
  { id, start, end: body.end, facts: 0U, }
}

///|
/// Parse a restricted optional label and resolve it within the current function.
fn Context::jump_statement(self : Context) -> Parsed raise {
  let token = self.current
  let is_continue = token.kind == KwContinue
  self.advance()
  let mut label : @ast.NodeId? = None
  let mut end = token.span.end
  let mut valid = if is_continue {
    self.loops > 0
  } else {
    self.loops > 0 || self.switches > 0
  }
  if !self.current.newline_before() && self.identifier_allowed(self.current) {
    let name = self.current
    valid = false
    for index = self.labels.length() - 1
        index >= self.label_base
        index = index - 1 {
      if self.label_matches(self.labels[index], name) {
        valid = !is_continue || self.labels[index].iteration
        break
      }
    }
    label = Some(self.builder.identifier(name.span, role=Name))
    end = name.span.end
    self.advance()
  }
  if !valid {
    self.error(InvalidJumpTarget, { start: token.span.start, end, })
  }
  end = self.semicolon(end)
  let span : @source.Span = { start: token.span.start, end, }
  let id = if is_continue {
    self.builder.continue_statement(label, span)
  } else {
    self.builder.break_statement(label, span)
  }
  { id, start: token.span.start, end, facts: 0U, }
}
