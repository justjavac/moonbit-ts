///|
/// Parse object lists in source order and check repeated prototype setters.
fn Context::object_expression(self : Context) -> Parsed raise {
  self.enter()
  let open = self.current
  self.advance()
  let base = self.scratch.length()
  let mut end = open.span.end
  let mut prototype = false
  for ;; {
    if self.current.kind
      is (RightBrace | RightParen | RightBracket | Semicolon | Eof) {
      break
    }
    let before = self.current.span.start
    let property = self.object_property()
    let setter = (property.facts & FACT_PROTOTYPE_SETTER) != 0U
    if setter && prototype {
      self.error(DuplicateProto, { start: property.start, end: property.end, })
    }
    prototype = prototype || setter
    self.scratch.push(property.id)
    end = property.end
    if self.current.kind == Comma {
      self.advance()
      continue
    }
    if self.current.kind
      is (RightBrace | RightParen | RightBracket | Semicolon | Eof) {
      break
    }
    ignore(self.expect(Comma, "','"))
    if self.current.span.start == before {
      self.advance()
    }
  }
  let properties = self.list(base)
  if self.current.kind == RightBrace {
    end = self.current.span.end
    self.advance()
  } else {
    ignore(self.expect(RightBrace, "'}'"))
  }
  let span : @source.Span = { start: open.span.start, end, }
  let id = self.builder.object_expression(properties, span)
  self.leave()
  { id, start: span.start, end, facts: 0U, }
}
