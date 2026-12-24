///|
/// Parse elements with explicit elision nodes and one nested scratch checkpoint.
fn Context::array_expression(self : Context) -> Parsed raise {
  self.enter()
  let open = self.current
  self.advance()
  let base = self.scratch.length()
  let mut end = open.span.end
  for ;; {
    if self.current.kind
      is (RightBracket | RightParen | RightBrace | Semicolon | Eof) {
      break
    }
    let token = self.current
    if token.kind == Comma {
      self.scratch_push(
        self.scratch,
        self.builder.array_hole({
          start: token.span.start,
          end: token.span.start,
        }),
      )
      end = token.span.end
      self.advance()
      continue
    }
    let spread = token.kind == Ellipsis
    if spread {
      self.advance()
    }
    let element = self.expression(2)
    let element_id = if spread {
      self.builder.spread(element.id, {
        start: token.span.start,
        end: element.end,
      })
    } else {
      element.id
    }
    self.scratch_push(self.scratch, element_id)
    end = element.end
    if self.current.kind == Comma {
      if spread {
        self.scratch_push(self.rest_commas, element_id)
      }
      self.advance()
      continue
    }
    if self.current.kind
      is (RightBracket | RightParen | RightBrace | Semicolon | Eof) {
      break
    }
    ignore(self.expect(Comma, "','"))
    if self.current.span.start == token.span.start {
      self.advance()
    }
  }
  let elements = self.list(base)
  if self.current.kind == RightBracket {
    end = self.current.span.end
    self.advance()
  } else {
    ignore(self.expect(RightBracket, "']'"))
  }
  let span : @source.Span = { start: open.span.start, end, }
  let id = self.builder.array_expression(elements, span)
  self.leave()
  { id, start: span.start, end, facts: FACT_PATTERN_COVER, }
}
