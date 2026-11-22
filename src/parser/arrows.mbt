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
    self.parameter_scratch.push(token)
  }
  { nodes: self.builder.list([parameter.id]), simple: true, }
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
      ignore(self.scanner.next())
    }
    self.charge(1)
    let first = self.scanner.next()
    if first.kind is (LeftBracket | LeftBrace | Ellipsis) {
      true
    } else if first.kind == RightParen {
      self.charge(1)
      self.scanner.next().kind == Arrow
    } else if first.kind.is_identifier_name() {
      self.charge(1)
      let next = self.scanner.next()
      if next.kind is (Equals | Comma) {
        true
      } else if next.kind == RightParen {
        self.charge(1)
        self.scanner.next().kind == Arrow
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
/// Complete a committed head, reset body grammar, then restore its caller frame.
fn Context::arrow_body(
  self : Context,
  parameters : FormalParameters,
  state : ParserState,
  is_async~ : Bool,
  allow_in~ : Bool,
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
    return NotArrow
  }
  let mut is_async = false
  {
    if !token.kind.is_identifier_name() {
      return NotArrow
    }
    self.charge(1)
    let next = self.scanner.peek()
    if next.kind == Arrow {
      let state = self.save_state()
      self.enter()
      self.arrow_frame(is_async=false)
      let parameters = self.arrow_identifier_parameter()
      return ParsedArrow(
        self.arrow_body(parameters, state, is_async=false, allow_in~),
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
  if self.scanner.peek().kind == LeftParen &&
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
