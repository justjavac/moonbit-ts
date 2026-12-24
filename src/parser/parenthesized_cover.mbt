///|
/// Parse JS cover elements once; classify a group or bind arrow targets at `=>`.
fn Context::parenthesized_cover(
  self : Context,
  allow_arrow~ : Bool,
  allow_in~ : Bool,
) -> Parsed raise {
  let state = self.save_state()
  let open = self.current
  self.advance()
  let first_token = self.current
  let base = self.scratch.length()
  let mut first_start = 0
  let mut first_end = 0
  let mut first_facts = 0U
  let mut inner_end = self.current.span.start
  let mut trailing_comma = false
  for ;; {
    if self.current.kind is (RightParen | Eof) {
      break
    }
    let token = self.current
    let spread = token.kind == Ellipsis
    if spread {
      self.advance()
    }
    let value = self.expression(2)
    let value = if spread {
      let span : @source.Span = { start: token.span.start, end: value.end, }
      Parsed::{
        id: self.builder.spread(value.id, span),
        start: span.start,
        end: span.end,
        facts: 0U,
      }
    } else {
      value
    }
    if self.scratch.length() == base {
      first_start = value.start
      first_end = value.end
      first_facts = value.facts
    }
    self.scratch_push(self.scratch, value.id)
    inner_end = value.end
    if self.current.kind != Comma {
      break
    }
    if spread {
      self.scratch_push(self.rest_commas, value.id)
    }
    self.advance()
    if self.current.kind == RightParen {
      trailing_comma = true
      break
    }
  }
  let close = self.current
  let end = if close.kind == RightParen {
    self.advance()
    close.span.end
  } else {
    ignore(self.expect(RightParen, "')'"))
    inner_end
  }
  if allow_arrow && self.current.kind == Arrow {
    self.enter()
    self.arrow_frame(is_async=false)
    let mut simple = true
    let count = self.scratch.length() - base
    for index in 0..<count {
      self.charge(1)
      let id = self.scratch[base + index]
      let rest = self.builder.kind(id) == SpreadElement
      simple = simple &&
        self.builder.kind(id) == Identifier &&
        self.group_index(id) < 0
      if rest &&
        (index + 1 != count || trailing_comma || self.rest_has_comma(id)) {
        self.pattern_error(
          id, true, "rest must be last without a trailing comma",
        )
      } else {
        self.to_pattern(id, binding=true)
      }
      if !state.frame.in_parameters {
        self.check_parameter_expressions(id)
      }
      if count == 1 && self.builder.kind(id) == Identifier {
        self.charge(1)
        self.scratch_push(self.parameter_scratch, first_token)
      } else {
        self.collect_parameter_names(id)
      }
    }
    let parameters : FormalParameters = {
      nodes: self.list(base),
      simple,
      end: close.span.end,
    }
    return self.arrow_body(parameters, state, is_async=false, allow_in~)
  }
  if self.scratch.length() == base {
    let span : @source.Span = {
      start: close.span.start,
      end: close.span.start,
    }
    self.error(ExpectedExpression, span)
    let value : Parsed = {
      id: self.builder.error_node(span),
      start: span.start,
      end: span.end,
      facts: 0U,
    }
    first_start = value.start
    first_end = value.end
    self.scratch_push(self.scratch, value.id)
    inner_end = value.end
  }
  if trailing_comma {
    let span : @source.Span = {
      start: close.span.start,
      end: close.span.start,
    }
    self.error(ExpectedExpression, span)
    self.scratch_push(self.scratch, self.builder.error_node(span))
    inner_end = span.end
  }
  for index in base..<self.scratch.length() {
    self.charge(1)
    let id = self.scratch[index]
    if self.builder.kind(id) == SpreadElement {
      self.error(ExpectedExpression, self.builder.span(id))
      self.builder.recover_node(id)
    }
  }
  let first : Parsed = {
    id: self.scratch[base],
    start: first_start,
    end: first_end,
    facts: first_facts,
  }
  let inner = if self.scratch.length() - base == 1 {
    self.scratch.truncate(base)
    first
  } else {
    let span : @source.Span = { start: first.start, end: inner_end, }
    Parsed::{
      id: self.builder.sequence(self.list(base), span),
      start: span.start,
      end: span.end,
      facts: 0U,
    }
  }
  let span : @source.Span = { start: open.span.start, end, }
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
    (if (inner.facts & FACT_ASSERTION_TARGET) != 0U {
      FACT_ASSIGNABLE
    } else {
      0U
    }) |
    FACT_GROUPED,
  }
}
