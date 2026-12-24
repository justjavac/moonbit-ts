///|
fn Context::tuple_type(self : Context) -> (@ast.NodeId, Int32) raise {
  let start = self.current.span.start
  let mut end = self.current.span.end
  let mut flags = 0U
  let base = self.scratch.length()
  self.advance()
  while self.current.kind != RightBracket {
    let (item, item_end) = self.tuple_element(end)
    self.scratch_push(self.scratch, item)
    flags = flags | (self.builder.flags(item) & @ast.RECOVERED)
    end = item_end
    if self.current.kind != Comma {
      break
    }
    end = self.current.span.end
    self.advance()
  }
  let close = self.current
  if self.expect(RightBracket, "']'") {
    end = close.span.end
  } else {
    flags = flags | @ast.RECOVERED
  }
  (self.builder.tuple_type(self.list(base), { start, end, }, flags~), end)
}

///|
fn Context::tuple_element(
  self : Context,
  anchor : Int32,
) -> (@ast.NodeId, Int32) raise {
  let token = self.current
  let mut flags = 0U
  let mut anchor = anchor
  if token.kind == Ellipsis {
    self.advance()
    flags = @ast.TUPLE_REST
    anchor = token.span.end
  }
  let label = if self.tuple_label() {
    let label = self.current.span
    self.advance()
    if self.current.kind == QuestionMark {
      flags = flags | @ast.TUPLE_OPTIONAL
      self.advance()
    }
    anchor = self.current.span.end
    self.advance()
    Some(self.builder.identifier(label, role=Name))
  } else {
    None
  }
  let (annotation, end) = self.type_annotation(anchor)
  let mut end = end
  if label is None && self.current.kind == QuestionMark {
    flags = flags | @ast.TUPLE_OPTIONAL
    end = self.current.span.end
    self.advance()
  }
  if label is None && flags == 0U {
    return (annotation, end)
  }
  flags = flags | (self.builder.flags(annotation) & @ast.RECOVERED)
  (
    self.builder.tuple_element(
      label,
      annotation,
      { start: token.span.start, end, },
      flags~,
    ),
    end,
  )
}

///|
/// Distinguish a labeled optional element from an unnamed optional reference.
fn Context::tuple_label(self : Context) -> Bool raise {
  if !self.current.kind.is_identifier_name() {
    return false
  }
  match self.lookahead().kind {
    Colon => true
    QuestionMark => self.second_lookahead().kind == Colon
    _ => false
  }
}
