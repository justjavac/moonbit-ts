///|
/// Classify a possible prototype setter, decoding only candidate escaped names.
fn Context::prototype_key(self : Context, token : @lexer.Token) -> Bool raise {
  let raw = self.scanner.source().slice(token.span).unwrap()
  if token.kind.is_identifier_name() {
    if raw == b"__proto__" {
      return true
    }
    if (token.flags & @lexer.HAS_ESCAPE) == 0U ||
      raw.length() < 9 ||
      !(raw[0] == b'_' || raw[0] == b'\\') {
      return false
    }
    self.charge(raw.length())
    (token.identifier_text(self.scanner.source()) == b"__proto__") catch {
      _ => false
    }
  } else if token.kind == StringLiteral {
    if raw == b"'__proto__'" || raw == b"\"__proto__\"" {
      return true
    }
    if (token.flags & @lexer.HAS_ESCAPE) == 0U ||
      raw.length() < 11 ||
      !(raw[1] == b'_' || raw[1] == b'\\') {
      return false
    }
    self.charge(raw.length())
    let store = @lexer.CookedStore(self.scanner.source())
    let units = store.string_text(token).units() catch { _ => return false }
    let expected : ArrayView[UInt16] = [95, 95, 112, 114, 111, 116, 111, 95, 95]
    units == expected
  } else {
    false
  }
}

///|
/// Consume a malformed/unsupported property tail within its containing object.
fn Context::property_tail(self : Context, initial_end : Int32) -> Int32 raise {
  let mut depth = 0
  let mut end = initial_end
  for ;; {
    let kind = self.current.kind
    if kind == Eof ||
      (
        depth == 0 &&
        kind is (Comma | RightBrace | RightBracket | RightParen | Semicolon)
      ) {
      break
    }
    if kind is (LeftParen | LeftBracket | LeftBrace) {
      if depth >= self.max_depth - self.depth {
        raise WorkLimit
      }
      depth += 1
    } else if kind is (RightParen | RightBracket | RightBrace) {
      depth -= 1
    }
    end = self.current.span.end
    self.advance()
  }
  end
}

///|
/// Build init/shorthand/computed/spread fields and retain a scalar setter fact.
fn Context::object_property(self : Context) -> Parsed raise {
  let token = self.current
  if token.kind == Ellipsis {
    self.advance()
    let value = self.expression(2)
    let span : @source.Span = { start: token.span.start, end: value.end, }
    return {
      id: self.builder.spread(value.id, span),
      start: span.start,
      end: span.end,
      facts: 0U,
    }
  }
  let computed = token.kind == LeftBracket
  let key : Parsed = if computed {
    self.advance()
    let key = self.expression(1)
    if self.current.kind == RightBracket {
      self.advance()
    } else {
      ignore(self.expect(RightBracket, "']'"))
    }
    key
  } else if token.kind is (StringLiteral | NumericLiteral | BigIntLiteral) {
    let id = self.literal(token)
    self.advance()
    { id, start: token.span.start, end: token.span.end, facts: 0U, }
  } else {
    let key = self.property_name()
    if token.kind == PrivateIdentifier {
      self.error(InvalidObjectProperty, token.span)
    }
    key
  }
  let mut prototype = false
  let mut shorthand = false
  let mut recovered = false
  let mut initialized_cover = false
  let value = if self.current.kind == Colon {
    if !computed {
      prototype = self.prototype_key(token)
    }
    self.advance()
    self.expression(2)
  } else if !computed &&
    self.identifier_allowed(token) &&
    self.current.kind == Equals {
    shorthand = true
    initialized_cover = true
    let name = self.builder.identifier(token.span)
    self.advance()
    let right = self.expression(2)
    {
      id: self.builder.assignment(name, right.id, {
        start: token.span.start,
        end: right.end,
      }),
      start: token.span.start,
      end: right.end,
      facts: 0U,
    }
  } else if !computed &&
    self.identifier_allowed(token) &&
    self.current.kind is (Comma | RightBrace | Eof) {
    shorthand = true
    {
      id: self.builder.identifier(token.span),
      start: token.span.start,
      end: token.span.end,
      facts: 0U,
    }
  } else {
    let raw = self.scanner.source().slice(token.span).unwrap()
    if self.current.kind == LeftParen ||
      (
        (raw == b"get" || raw == b"set" || raw == b"async") &&
        self.current.kind.is_identifier_name()
      ) {
      self.error(UnsupportedSyntax, token.span)
    } else {
      self.error(InvalidObjectProperty, token.span)
    }
    recovered = true
    let end = self.property_tail(key.end)
    let span : @source.Span = { start: key.end, end, }
    { id: self.builder.error_node(span), start: span.start, end, facts: 0U, }
  }
  let span : @source.Span = { start: token.span.start, end: value.end, }
  let property = self.builder.property(
    key.id,
    value.id,
    span,
    shorthand~,
    computed~,
    flags=if recovered { @ast.RECOVERED } else { 0U },
  )
  if initialized_cover {
    self.cover_errors.push({
      owner: @ast.NULL_NODE,
      site: property,
      code: InvalidObjectProperty,
    })
  }
  {
    id: property,
    start: span.start,
    end: span.end,
    facts: if prototype {
      FACT_PROTOTYPE_SETTER
    } else {
      0U
    },
  }
}
