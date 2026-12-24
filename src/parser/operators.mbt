///|
/// Retain target identity as scalar facts; ordinary names need no decoding.
fn Context::reference_facts(
  self : Context,
  token : @lexer.Token,
) -> UInt32 raise {
  let mut facts = FACT_ASSIGNABLE | FACT_IDENTIFIER
  if self.strict {
    let raw = self.scanner.source().slice(token.span).unwrap()
    let name = if raw == b"eval" || raw == b"arguments" {
      raw
    } else if (token.flags & @lexer.HAS_ESCAPE) != 0U {
      self.charge(raw.length())
      token.identifier_text(self.scanner.source())
    } else {
      raw
    }
    if name == b"eval" || name == b"arguments" {
      facts = facts | FACT_RESTRICTED_TARGET
    }
    if self.class_initializer != None && name == b"arguments" {
      self.error(
        if self.class_initializer == Static {
          InvalidStaticArguments
        } else {
          InvalidFieldArguments
        },
        token.span,
      )
    }
  }
  facts
}

///|
/// Check the current simple target domain; members/patterns extend these facts.
fn Context::check_target(self : Context, operand : Parsed) -> Unit {
  if (operand.facts & FACT_ASSIGNABLE) == 0U ||
    (self.strict && (operand.facts & FACT_RESTRICTED_TARGET) != 0U) {
    self.error(InvalidAssignmentTarget, {
      start: operand.start,
      end: operand.end,
    })
  }
}

///|
/// Parse prefix Unary/Update and postfix Update with explicit depth accounting.
fn Context::unary(self : Context) -> Parsed raise {
  let token = self.current
  if self.await_context && token.kind == KwAwait {
    return self.await_expression()
  }
  if token.kind == LessThan && self.lang == TypeScript {
    return self.angle_type_assertion()
  }
  if token.kind.unary_operator() is Some(operator) {
    self.enter()
    if (token.flags & @lexer.HAS_ESCAPE) != 0U {
      self.error(InvalidEscapedOperator, token.span)
    }
    self.advance()
    let operand = self.unary()
    if (operand.facts & FACT_PRIVATE_NAME) != 0U {
      self.error(InvalidPrivateName, { start: operand.start, end: operand.end, })
    }
    if operator == Delete &&
      (
        (operand.facts & FACT_PRIVATE_MEMBER) != 0U ||
        (self.strict && (operand.facts & FACT_IDENTIFIER) != 0U)
      ) {
      self.error(InvalidDelete, { start: token.span.start, end: operand.end, })
    }
    let span : @source.Span = { start: token.span.start, end: operand.end, }
    let id = self.builder.unary(operand.id, operator, span)
    self.leave()
    return { id, start: span.start, end: span.end, facts: FACT_UNARY, }
  }
  if token.kind.update_operator() is Some(operator) {
    self.enter()
    self.advance()
    let operand = self.unary()
    self.check_target(operand)
    let span : @source.Span = { start: token.span.start, end: operand.end, }
    let id = self.builder.update(operand.id, operator, span, prefix=true)
    self.leave()
    return { id, start: span.start, end: span.end, facts: 0U, }
  }
  let value = self.left_hand_side()
  self.postfix_update(value)
}

///|
/// Share the postfix update boundary with parenthesized expression/arrow covers.
fn Context::postfix_update(self : Context, value : Parsed) -> Parsed raise {
  if !self.current.newline_before() &&
    self.current.kind.update_operator() is Some(operator) {
    let end = self.current.span.end
    self.check_target(value)
    self.advance()
    let span : @source.Span = { start: value.start, end, }
    {
      id: self.builder.update(value.id, operator, span, prefix=false),
      start: span.start,
      end,
      facts: 0U,
    }
  } else {
    value
  }
}

///|
/// Build an infix result and check ungrouped power/logical boundaries.
fn Context::infix(
  self : Context,
  left : Parsed,
  right : Parsed,
  token : @lexer.Token,
  operator : @ast.Operator,
) -> Parsed raise @ast.AstError {
  let span : @source.Span = { start: left.start, end: right.end, }
  if operator.is_word() && (token.flags & @lexer.HAS_ESCAPE) != 0U {
    self.error(InvalidEscapedOperator, token.span)
  }
  let (id, facts) = match operator.position() {
    Binary => {
      if operator == Exponent && (left.facts & FACT_UNARY) != 0U {
        self.error(InvalidExponentiation, token.span)
      }
      (self.builder.binary(left.id, right.id, operator, span), 0U)
    }
    Logical => {
      let forbidden = if operator == Nullish {
        FACT_LOGICAL
      } else {
        FACT_NULLISH
      }
      if ((left.facts | right.facts) & forbidden) != 0U {
        self.error(InvalidNullishMix, token.span)
      }
      (
        self.builder.logical(left.id, right.id, operator, span),
        if operator == Nullish {
          FACT_NULLISH
        } else {
          FACT_LOGICAL
        },
      )
    }
    Assignment => {
      self.check_target(left)
      (self.builder.assignment(left.id, right.id, span, operator~), 0U)
    }
    _ => raise @ast.AstError::InvalidPayload
  }
  { id, start: span.start, end: span.end, facts, }
}
