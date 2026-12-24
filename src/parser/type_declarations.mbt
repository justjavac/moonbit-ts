///|
/// Contextual declaration keywords remain expressions without a same-line name.
fn Context::starts_type_declaration(self : Context) -> Bool raise ParseStop {
  if !self.lang.is_typescript() ||
    !(self.current.kind is (KwType | KwInterface)) ||
    (self.current.flags & @lexer.HAS_ESCAPE) != 0U {
    return false
  }
  self.charge(1)
  let name = self.lookahead()
  !name.newline_before() && self.identifier_allowed(name)
}

///|
/// Parse a type-only declaration with a shared parameter and member grammar.
fn Context::type_declaration(self : Context) -> Parsed raise {
  self.enter()
  let before = self.diagnostics.length()
  let keyword = self.current
  self.advance()
  let token = self.current
  let (name, name_end) = if self.identifier_allowed(token) {
    self.advance()
    (self.builder.identifier(token.span, role=Binding), token.span.end)
  } else {
    let anchor = keyword.span.end
    (self.missing_type(anchor, "a declaration name"), anchor)
  }
  let empty = @ast.IndexRange::checked(0, 0, 0).unwrap()
  let parameters = self.type_parameters()
  let types = parameters.unwrap_or(empty)
  let head_end = if types.length() == 0 {
    name_end
  } else {
    let last = self.builder.list_at(types, types.length() - 1)
    self.builder.span(last).end
  }
  let (tail, bases, end) = if keyword.kind == KwInterface {
    let (bases, heritage_end) = self.type_heritage(
      KwExtends,
      "'extends'",
      head_end,
    )
    let open = self.current.span
    let (body, end) = if self.expect(LeftBrace, "'{'") {
      let (members, end, flags) = self.type_members(open.end)
      let body = self.builder.type_literal(
        members,
        { start: open.start, end, },
        flags~,
      )
      (body, end)
    } else {
      let span : @source.Span = { start: heritage_end, end: heritage_end, }
      (self.builder.error_node(span), heritage_end)
    }
    (body, bases, end)
  } else {
    let equals = self.current.span
    let anchor = if self.expect(Equals, "'='") { equals.end } else { head_end }
    let (value, end) = self.type_annotation(anchor)
    (value, empty, self.semicolon(end))
  }
  let span : @source.Span = { start: keyword.span.start, end, }
  let flags = if before == self.diagnostics.length() {
    0U
  } else {
    @ast.RECOVERED
  }
  let id = if keyword.kind == KwInterface {
    self.builder.interface_declaration(name, types, bases, tail, span, flags~)
  } else {
    self.builder.type_alias_declaration(name, types, tail, span, flags~)
  }
  self.leave()
  { id, start: span.start, end, facts: 0U, }
}

///|
/// Parse comma-delimited, qualified base or implemented interface types.
fn Context::type_heritage(
  self : Context,
  marker : @lexer.TokenKind,
  spelling : String,
  end : Int32,
) -> (@ast.IndexRange, Int32) raise {
  let base = self.scratch.length()
  let mut end = end
  if self.current.kind == marker {
    let keyword = self.current
    if !self.expect(marker, spelling) {
      self.advance()
    }
    end = keyword.span.end
    for ;; {
      let token = self.current
      if !token.kind.is_identifier_name() ||
        (token.newline_before() && self.type_name_crosses_statement()) {
        let missing = self.missing_type(end, "a heritage type")
        self.scratch_push(self.scratch, missing)
        break
      }
      let (reference, next) = self.named_type(token, query=false)
      self.scratch_push(self.scratch, reference)
      end = next
      if self.current.kind != Comma {
        break
      }
      end = self.current.span.end
      self.advance()
      if self.current.kind == LeftBrace {
        break
      }
    }
  }
  (self.list(base), end)
}
