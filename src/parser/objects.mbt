///|
/// Parse object lists in source order and check repeated prototype setters.
fn Context::object_expression(self : Context) -> Parsed raise {
  self.enter()
  let open = self.current
  self.advance()
  let base = self.scratch.length()
  let issue_base = self.cover_errors.length()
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
      self.scratch_push(self.cover_errors, {
        owner: @ast.NULL_NODE,
        site: property.id,
        code: DuplicateProto,
      })
    }
    prototype = prototype || setter
    self.scratch_push(self.scratch, property.id)
    end = property.end
    if self.current.kind == Comma {
      if self.builder.kind(property.id) == SpreadElement {
        self.scratch_push(self.rest_commas, property.id)
      }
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
  for index in issue_base..<self.cover_errors.length() {
    self.charge(1)
    let issue = self.cover_errors[index]
    if issue.owner == @ast.NULL_NODE {
      self.cover_errors[index] = { ..issue, owner: id.raw(), }
    }
  }
  self.leave()
  { id, start: span.start, end, facts: FACT_PATTERN_COVER, }
}
