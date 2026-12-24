///|
/// A mapped key is selected by `[Identifier in`, including after `readonly`.
fn Context::mapped_type_start(self : Context) -> Bool raise {
  match self.current.kind {
    Plus | Minus => self.lookahead().kind == KwReadonly
    LeftBracket =>
      self.identifier_allowed(self.lookahead()) &&
      self.second_lookahead().kind == KwIn
    KwReadonly if self.lookahead().kind == LeftBracket => {
      self.charge(4)
      let checkpoint = self.scanner.checkpoint() catch {
        @lexer.CheckpointError::LimitExceeded => raise ParseStop::WorkLimit
        error => raise error
      }
      let mapped = {
        errdefer self.scanner.rewind(checkpoint)
        ignore(self.next_probe())
        self.identifier_allowed(self.next_probe()) &&
        self.lookahead().kind == KwIn
      }
      self.scanner.rewind(checkpoint)
      mapped
    }
    _ => false
  }
}

///|
fn Context::mapped_modifier(
  self : Context,
  marker : @lexer.TokenKind,
  spelling : String,
  anchor : Int32,
) -> (@ast.MappedModifier, Int32) raise ParseStop {
  let token = self.current
  if !(token.kind == marker || token.kind is (Plus | Minus)) {
    return (Absent, anchor)
  }
  let modifier : @ast.MappedModifier = match token.kind {
    Plus => Add
    Minus => Remove
    _ => Bare
  }
  if modifier != Bare {
    self.advance()
  }
  let end = self.current.span.end
  (modifier, if self.expect(marker, spelling) { end } else { token.span.end })
}

///|
fn Context::mapped_parameter(
  self : Context,
  anchor : Int32,
) -> (@ast.NodeId, Int32) raise {
  let errors = self.diagnostics.length()
  let token = self.current
  let (name, start, end) = if token.kind.is_identifier_name() {
    self.advance()
    (
      self.builder.identifier(token.span, role=Binding),
      token.span.start,
      token.span.end,
    )
  } else {
    (self.missing_type(anchor, "a mapped key name"), anchor, anchor)
  }
  let in_end = self.current.span.end
  let (key, end) = self.type_annotation(
    if self.expect(KwIn, "'in'") {
      in_end
    } else {
      end
    },
  )
  let flags = (self.builder.flags(key) & @ast.RECOVERED) |
    (if self.diagnostics.length() != errors { @ast.RECOVERED } else { 0U })
  (
    self.builder.type_parameter(name, Some(key), None, { start, end, }, flags~),
    end,
  )
}

///|
fn Context::mapped_type(
  self : Context,
  open : @source.Span,
) -> (@ast.NodeId, Int32) raise {
  let errors = self.diagnostics.length()
  let (readonly_modifier, end) = self.mapped_modifier(
    KwReadonly,
    "'readonly'",
    open.end,
  )
  let bracket_end = self.current.span.end
  let (parameter, end) = self.mapped_parameter(
    if self.expect(LeftBracket, "'['") {
      bracket_end
    } else {
      end
    },
  )
  let (name_type, end) = if self.current.kind == KwAs {
    let token = self.current
    if (token.flags & @lexer.HAS_ESCAPE) != 0U {
      self.error(InvalidIdentifierEscape, token.span)
    }
    self.advance()
    let (name, end) = self.type_annotation(token.span.end)
    (Some(name), end)
  } else {
    (None, end)
  }
  let close = self.current.span
  let end = if self.expect(RightBracket, "']'") { close.end } else { end }
  let (optional, end) = self.mapped_modifier(QuestionMark, "'?'", end)
  let value_type = self.optional_type_annotation()
  let end = if value_type is Some(value) {
    self.builder.span(value).end
  } else {
    end
  }
  let (members, end, flags) = self.type_members(self.semicolon(end))
  let flags = flags |
    (if self.diagnostics.length() != errors { @ast.RECOVERED } else { 0U })
  (
    self.builder.mapped_type(
      parameter,
      name_type,
      value_type,
      members,
      { start: open.start, end, },
      readonly_modifier~,
      optional~,
      flags~,
    ),
    end,
  )
}
