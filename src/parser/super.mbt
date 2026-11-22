///|
/// A SuperProperty and SuperCall use separate lexical permissions before suffixes.
fn Context::super_expression(self : Context) -> Parsed raise {
  let token = self.current
  self.advance()
  match self.current.kind {
    Dot | LeftBracket =>
      if !self.super_property {
        self.error(InvalidSuperProperty, token.span)
      }
    LeftParen =>
      if !self.super_call {
        self.error(InvalidSuperCall, token.span)
      }
    _ => self.error(InvalidSuperExpression, token.span)
  }
  {
    id: self.builder.super_expression(token.span),
    start: token.span.start,
    end: token.span.end,
    facts: 0U,
  }
}
