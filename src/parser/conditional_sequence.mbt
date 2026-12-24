///|
/// The consequent always permits In; the alternate inherits its caller's goal.
fn Context::conditional(
  self : Context,
  condition : Parsed,
  allow_in~ : Bool,
  jsx_slot~ : Bool = false,
) -> Parsed raise {
  self.advance()
  let consequent = self.expression(2, jsx_slot~)
  ignore(self.expect(Colon, "':'"))
  let alternate = self.expression(2, allow_in~, jsx_slot~)
  let span : @source.Span = { start: condition.start, end: alternate.end, }
  {
    id: self.builder.conditional(
      condition.id,
      consequent.id,
      alternate.id,
      span,
    ),
    start: span.start,
    end: span.end,
    facts: 0U,
  }
}

///|
/// Publish one flat comma list; each item is an AssignmentExpression.
fn Context::sequence(
  self : Context,
  first : Parsed,
  allow_in~ : Bool,
  jsx_slot~ : Bool = false,
) -> Parsed raise {
  let base = self.scratch.length()
  self.scratch_push(self.scratch, first.id)
  let mut end = first.end
  for ;; {
    self.advance()
    let value = self.expression(2, allow_in~, jsx_slot~)
    self.scratch_push(self.scratch, value.id)
    end = value.end
    if self.current.kind != Comma {
      break
    }
  }
  let expressions = self.list(base)
  let span : @source.Span = { start: first.start, end, }
  {
    id: self.builder.sequence(expressions, span),
    start: span.start,
    end,
    facts: 0U,
  }
}
