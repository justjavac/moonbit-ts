///|
/// Parse operators, conditional and comma with production-local In permission.
fn Context::expression(
  self : Context,
  minimum : Int32,
  allow_in~ : Bool = true,
) -> Parsed raise {
  self.enter()
  let mut left = self.unary()
  for ;; {
    let operator = self.current.kind.operator()
    if (left.facts & FACT_PRIVATE_NAME) != 0U &&
      !(allow_in &&
      operator is Some(operator) &&
      operator == In &&
      operator.precedence() >= minimum) {
      self.error(InvalidPrivateName, { start: left.start, end: left.end, })
    }
    if minimum <= 3 && self.current.kind == QuestionMark {
      left = self.conditional(left, allow_in~)
      continue
    }
    if minimum <= 1 && self.current.kind == Comma {
      left = self.sequence(left, allow_in~)
      break
    }
    guard operator is Some(operator) &&
      operator.position() is (Binary | Logical | Assignment) &&
      (allow_in || operator != In) &&
      operator.precedence() >= minimum else {
      break
    }
    let token = self.current
    if operator == Assign && (left.facts & FACT_PATTERN_COVER) != 0U {
      self.to_pattern(left.id, binding=false)
      left = { ..left, facts: FACT_ASSIGNABLE, }
    }
    self.advance()
    let precedence = operator.precedence()
    let right = self.expression(
      if operator.is_right_associative() {
        precedence
      } else {
        precedence + 1
      },
      allow_in~,
    )
    left = self.infix(left, right, token, operator)
  }
  self.leave()
  left
}

///|
/// Parse ordinary literals, Unicode/contextual identifiers and parentheses.
fn Context::primary(self : Context) -> Parsed raise {
  let token = self.primary_token()
  if self.identifier_allowed(token) {
    let facts = self.reference_facts(token)
    self.advance()
    {
      id: self.builder.identifier(token.span),
      start: token.span.start,
      end: token.span.end,
      facts,
    }
  } else {
    match token.kind {
      LeftBracket => self.array_expression()
      LeftBrace => self.object_expression()
      TemplateHead | NoSubstitutionTemplate => self.template_literal(false)
      PrivateIdentifier => {
        self.advance()
        {
          id: self.builder.private_identifier(token.span),
          start: token.span.start,
          end: token.span.end,
          facts: FACT_PRIVATE_NAME,
        }
      }
      _ if token.kind.is_keyword() && (token.flags & @lexer.HAS_ESCAPE) != 0U => {
        self.error(UnexpectedToken, token.span)
        self.advance()
        {
          id: self.builder.error_node(token.span),
          start: token.span.start,
          end: token.span.end,
          facts: 0U,
        }
      }
      NumericLiteral
      | BigIntLiteral
      | StringLiteral
      | KwTrue
      | KwFalse
      | KwNull
      | KwThis
      | RegExpLiteral => {
        let id = self.literal(token)
        self.advance()
        {
          id,
          start: token.span.start,
          end: token.span.end,
          facts: if token.kind == StringLiteral {
            FACT_STRING_LITERAL
          } else {
            0U
          },
        }
      }
      KwFunction => self.function(declaration=false)
      LeftParen => {
        self.advance()
        let inner = self.expression(1)
        let end = if self.current.kind == RightParen {
          let end = self.current.span.end
          self.advance()
          end
        } else {
          ignore(self.expect(RightParen, "')'"))
          inner.end
        }
        let span : @source.Span = { start: token.span.start, end, }
        let id = if self.preserve_parens {
          self.builder.parenthesized(inner.id, span)
        } else {
          inner.id
        }
        self.remember_group(id, span)
        {
          id,
          start: span.start,
          end: span.end,
          facts: (
            inner.facts &
            (
              FACT_ASSIGNABLE |
              FACT_IDENTIFIER |
              FACT_RESTRICTED_TARGET |
              FACT_PRIVATE_MEMBER
            )
          ) |
          FACT_GROUPED,
        }
      }
      _ => {
        if token.kind != Unknown {
          self.error(ExpectedExpression, token.span)
        }
        let synchronization = token.kind == Eof ||
          token.kind == Semicolon ||
          token.kind == RightParen ||
          token.kind == RightBrace ||
          token.kind == RightBracket ||
          token.kind == Colon ||
          token.kind == Comma
        let span : @source.Span = if synchronization {
          { start: token.span.start, end: token.span.start, }
        } else {
          token.span
        }
        if !synchronization {
          self.advance()
        }
        {
          id: self.builder.error_node(span),
          start: span.start,
          end: span.end,
          facts: 0U,
        }
      }
    }
  }
}
