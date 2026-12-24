///|
/// Parse operators, conditional and comma with production-local In permission.
fn Context::expression(
  self : Context,
  minimum : Int32,
  allow_in~ : Bool = true,
  jsx_slot~ : Bool = false,
) -> Parsed raise {
  self.enter()
  if minimum <= 2 && self.yield_context && self.current.kind == KwYield {
    let value = self.yield_expression(allow_in~)
    let result = if minimum <= 1 && self.current.kind == Comma {
      self.sequence(value, allow_in~, jsx_slot~)
    } else {
      value
    }
    self.leave()
    return result
  }
  if minimum <= 2 && self.try_arrow(allow_in) is ParsedArrow(arrow) {
    let result = if minimum <= 1 && self.current.kind == Comma {
      self.sequence(arrow, allow_in~, jsx_slot~)
    } else {
      arrow
    }
    self.leave()
    return result
  }
  let mut left = if self.current.kind == LeftParen {
    let value = self.parenthesized_cover(allow_arrow=minimum <= 2, allow_in~)
    if (value.facts & FACT_ARROW) != 0U {
      let result = if minimum <= 1 && self.current.kind == Comma {
        self.sequence(value, allow_in~, jsx_slot~)
      } else {
        value
      }
      self.leave()
      return result
    }
    self.postfix_update(self.suffix(value))
  } else {
    self.unary()
  }
  for ;; {
    if jsx_slot && self.jsx_slot_ends_before_close() {
      break
    }
    let operator = self.current.kind.operator()
    if (left.facts & FACT_PRIVATE_NAME) != 0U &&
      !(allow_in &&
      operator is Some(operator) &&
      operator == In &&
      operator.precedence() >= minimum) {
      self.error(InvalidPrivateName, { start: left.start, end: left.end, })
    }
    if minimum <= 3 && self.current.kind == QuestionMark {
      left = self.conditional(left, allow_in~, jsx_slot~)
      if minimum <= 1 && self.current.kind == Comma {
        left = self.sequence(left, allow_in~, jsx_slot~)
      }
      break
    }
    if minimum <= 1 && self.current.kind == Comma {
      left = self.sequence(left, allow_in~, jsx_slot~)
      break
    }
    if self.current.kind is (KwAs | KwSatisfies) && self.lang.is_typescript() {
      if minimum > @ast.Operator::LessThan.precedence() ||
        self.current.newline_before() {
        break
      }
      left = self.type_assertion_suffix(left)
      continue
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
      jsx_slot~,
    )
    left = self.infix(left, right, token, operator)
    if operator.position() == Assignment {
      if minimum <= 1 && self.current.kind == Comma {
        left = self.sequence(left, allow_in~, jsx_slot~)
      }
      break
    }
  }
  self.leave()
  left
}

///|
/// Parse ordinary literals, Unicode/contextual identifiers and parentheses.
fn Context::primary(self : Context) -> Parsed raise {
  let token = self.primary_token()
  if self.async_function_prefix() {
    return self.function(declaration=false, is_async=true)
  }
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
      LessThan if self.lang is (Jsx | Tsx) => {
        let (element, _) = self.jsx_tree(Div)
        element
      }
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
      KwClass => self.class_definition(declaration=false)
      KwSuper => self.super_expression()
      LeftParen => self.parenthesized_cover(allow_arrow=false, allow_in=true)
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
