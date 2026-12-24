///|
/// Enter the header with inherited Yield/Await and lexical new.target permission.
fn Context::arrow_frame(self : Context, is_async~ : Bool) -> Unit {
  self.functions += 1
  self.loops = 0
  self.switches = 0
  self.label_base = self.labels.length()
  self.await_context = self.await_context || is_async
  self.in_parameters = true
}

///|
/// A certain single identifier head needs no speculative syntax transaction.
fn Context::arrow_identifier_parameter(
  self : Context,
) -> FormalParameters raise {
  let token = self.current
  let parameter = self.binding_pattern()
  if self.builder.kind(parameter.id) == Identifier {
    self.charge(1)
    self.scratch_push(self.parameter_scratch, token)
  }
  {
    nodes: self.builder.list([parameter.id]),
    simple: true,
    end: parameter.end,
  }
}

///|
/// Bounded lexical classification avoids AST transactions for ordinary groups/calls.
fn Context::parenthesized_arrow_candidate(
  self : Context,
  skip_open~ : Bool,
) -> Bool raise {
  self.charge(2)
  let checkpoint = self.scanner.checkpoint() catch {
    @lexer.CheckpointError::LimitExceeded => raise ParseStop::WorkLimit
    error => raise error
  }
  let candidate = {
    errdefer self.scanner.rewind(checkpoint)
    if skip_open {
      self.charge(1)
      ignore(self.next_probe())
    }
    self.charge(1)
    let first = self.next_probe()
    if first.kind is (LeftBracket | LeftBrace | Ellipsis) {
      true
    } else if first.kind == RightParen {
      self.charge(1)
      let next = self.next_probe().kind
      next == Arrow || (self.lang.is_typescript() && next == Colon)
    } else if first.kind.is_identifier_name() {
      self.charge(1)
      let next = self.next_probe()
      if next.kind is (Equals | Comma) ||
        (self.lang.is_typescript() && next.kind is (Colon | QuestionMark)) {
        true
      } else if next.kind == RightParen {
        self.charge(1)
        let next = self.next_probe().kind
        next == Arrow || (self.lang.is_typescript() && next == Colon)
      } else {
        false
      }
    } else {
      false
    }
  }
  self.scanner.rewind(checkpoint)
  candidate
}

///|
/// Reserve JSX-looking prefixes for tags unless the first type parameter disambiguates the arrow.
fn Context::tsx_arrow_candidate(self : Context, is_async : Bool) -> Bool raise {
  self.charge(2)
  let checkpoint = self.scanner.checkpoint() catch {
    @lexer.CheckpointError::LimitExceeded => raise ParseStop::WorkLimit
    error => raise error
  }
  let candidate = {
    errdefer self.scanner.rewind(checkpoint)
    if is_async {
      self.charge(1)
      ignore(self.next_probe())
    }
    self.charge(1)
    let first = self.next_probe()
    if self.identifier_allowed(first) {
      self.charge(1)
      match self.next_probe().kind {
        Comma | Equals => true
        KwExtends => {
          self.charge(1)
          !(self.next_probe().kind is (Equals | GreaterThan | Slash))
        }
        _ => false
      }
    } else {
      false
    }
  }
  self.scanner.rewind(checkpoint)
  candidate
}

///|
/// Complete a committed head, reset body grammar, then restore its caller frame.
fn Context::arrow_body(
  self : Context,
  parameters : FormalParameters,
  state : ParserState,
  is_async~ : Bool,
  allow_in~ : Bool,
  type_parameters? : @ast.IndexRange,
  return_type? : @ast.NodeId,
) -> Parsed raise {
  let arrow = self.current
  if arrow.newline_before() {
    self.error(LineTerminatorBeforeArrow, arrow.span)
  }
  self.advance()
  self.in_parameters = false
  self.await_context = is_async
  self.yield_context = false
  let expression_body = self.current.kind != LeftBrace
  let body = if expression_body {
    self.expression(2, allow_in~)
  } else {
    self.block(directives=true)
  }
  if !parameters.simple && self.function_strict_directive(body.id) is Some(span) {
    self.error(StrictNonSimpleParameters, span)
  }
  self.validate_parameter_names(state.parameters, duplicates=true)
  self.parameter_scratch.truncate(state.parameters)
  self.restore_frame(state.frame)
  self.labels.truncate(state.labels)
  self.scratch.truncate(state.scratch)
  self.quasi_scratch.truncate(state.quasi_scratch)
  let span : @source.Span = { start: state.current.span.start, end: body.end, }
  let id = self.builder.arrow_function(
    parameters.nodes,
    body.id,
    span,
    expression_body~,
    type_parameters?,
    return_type?,
    flags=if is_async { @ast.ASYNC } else { 0U },
  )
  self.leave()
  { id, start: span.start, end: span.end, facts: FACT_ARROW, }
}

///|
/// An inline attempt avoids the heap Some[Parsed] of a generic Option.
#valtype
priv enum ArrowAttempt {
  NotArrow
  ParsedArrow(Parsed)
}

///|
/// Try AssignmentExpression heads and rewind all owners for rejected candidates.
fn Context::try_arrow(self : Context, allow_in : Bool) -> ArrowAttempt raise {
  let token = self.current
  if token.kind == LeftParen {
    if self.lang.is_typescript() {
      return self.try_typed_arrow(allow_in, is_async=false, parenthesized=true)
    }
    return NotArrow
  }
  if token.kind == LessThan && self.lang.is_typescript() {
    return self.try_typed_arrow(allow_in, is_async=false, parenthesized=false)
  }
  let mut is_async = false
  {
    if !token.kind.is_identifier_name() {
      return NotArrow
    }
    self.charge(1)
    let next = self.lookahead()
    if next.kind == Arrow {
      let state = self.save_state()
      self.enter()
      self.arrow_frame(is_async=false)
      let parameters = self.arrow_identifier_parameter()
      return ParsedArrow(
        self.arrow_body(parameters, state, is_async=false, allow_in~),
      )
    }
    if token.kind == KwAsync &&
      self.lang.is_typescript() &&
      (token.flags & @lexer.HAS_ESCAPE) == 0U &&
      !next.newline_before() &&
      next.kind is (LeftParen | LessThan) {
      return self.try_typed_arrow(
        allow_in,
        is_async=true,
        parenthesized=next.kind == LeftParen,
      )
    }
    if token.kind != KwAsync ||
      (token.flags & @lexer.HAS_ESCAPE) != 0U ||
      next.newline_before() ||
      next.kind == KwFunction ||
      !(next.kind == LeftParen || next.kind.is_identifier_name()) {
      return NotArrow
    }
    is_async = true
  }
  let key = self.arrow_key(allow_in)
  if self.arrow_rejected(key) {
    return NotArrow
  }
  if self.lookahead().kind == LeftParen &&
    !self.parenthesized_arrow_candidate(skip_open=is_async) {
    return NotArrow
  }
  let checkpoint = self.checkpoint()
  let parameters = {
    errdefer self.rewind(checkpoint)
    self.enter()
    if is_async {
      self.advance()
    }
    self.arrow_frame(is_async~)
    if self.current.kind == LeftParen {
      self.formal_parameters()
    } else {
      self.arrow_identifier_parameter()
    }
  }
  if self.current.kind != Arrow {
    self.rewind(checkpoint)
    self.reject_arrow(key)
    return NotArrow
  }
  self.commit(checkpoint)
  ParsedArrow(
    self.arrow_body(parameters, checkpoint.state, is_async~, allow_in~),
  )
}

///|
/// Commit TS-specific heads only at the arrow delimiter. Other uses of
/// parentheses and angles retain their original AST, tokens and diagnostics.
fn Context::try_typed_arrow(
  self : Context,
  allow_in : Bool,
  is_async~ : Bool,
  parenthesized~ : Bool,
) -> ArrowAttempt raise {
  let key = self.arrow_key(allow_in)
  if self.arrow_rejected(key) ||
    (parenthesized && !self.parenthesized_arrow_candidate(skip_open=is_async)) ||
    (!parenthesized && self.lang == Tsx && !self.tsx_arrow_candidate(is_async)) {
    return NotArrow
  }
  let checkpoint = self.checkpoint()
  let (types, head) = {
    errdefer self.rewind(checkpoint)
    self.enter()
    if is_async {
      self.advance()
    }
    self.arrow_frame(is_async~)
    let types = self.type_parameters()
    let head = if self.current.kind == LeftParen {
      let parameters = self.formal_parameters(typed=true)
      let return_type = self.optional_return_type()
      Some((parameters, return_type))
    } else {
      None
    }
    (types, head)
  }
  if self.current.kind == Arrow && head is Some((parameters, return_type)) {
    self.commit(checkpoint)
    return ParsedArrow(
      self.arrow_body(
        parameters,
        checkpoint.state,
        is_async~,
        allow_in~,
        type_parameters?=types,
        return_type?,
      ),
    )
  }
  self.rewind(checkpoint)
  self.reject_arrow(key)
  NotArrow
}
