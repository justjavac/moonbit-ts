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
/// Build data/method/accessor properties while keeping prefix and key roles apart.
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
  let mut is_async = false
  let mut is_generator = false
  let mut kind : @ast.PropertyKind = Init
  if token.kind == KwAsync {
    self.charge(1)
    let next = self.lookahead()
    if !next.newline_before() &&
      (object_key_start(next.kind) || next.kind == Star) {
      is_async = true
      if (token.flags & @lexer.HAS_ESCAPE) != 0U {
        self.error(UnexpectedToken, token.span)
      }
      self.advance()
    }
  }
  if self.current.kind == Star {
    is_generator = true
    self.advance()
  }
  if !is_async && !is_generator && self.current.kind is (KwGet | KwSet) {
    self.charge(1)
    let prefix = self.current
    if object_key_start(self.lookahead().kind) {
      kind = if prefix.kind == KwGet { Get } else { Set }
      if (prefix.flags & @lexer.HAS_ESCAPE) != 0U {
        self.error(UnexpectedToken, prefix.span)
      }
      self.advance()
    }
  }
  let key_token = self.current
  let computed = key_token.kind == LeftBracket
  let key : Parsed = if computed {
    self.advance()
    let key = self.expression(2)
    if self.current.kind == RightBracket {
      self.advance()
    } else {
      ignore(self.expect(RightBracket, "']'"))
    }
    key
  } else if key_token.kind is (StringLiteral | NumericLiteral | BigIntLiteral) {
    let id = self.literal(key_token)
    self.advance()
    { id, start: key_token.span.start, end: key_token.span.end, facts: 0U, }
  } else {
    let key = self.property_name()
    if key_token.kind == PrivateIdentifier {
      self.error(InvalidObjectProperty, key_token.span)
    }
    key
  }
  if self.current.kind == LeftParen {
    let value = self.method_function(kind, is_async, is_generator)
    let span : @source.Span = { start: token.span.start, end: value.end, }
    return {
      id: self.builder.property(
        key.id,
        value.id,
        span,
        kind~,
        is_method=kind == Init,
        computed~,
      ),
      start: span.start,
      end: span.end,
      facts: 0U,
    }
  }
  let mut prototype = false
  let mut shorthand = false
  let mut recovered = false
  let mut initialized_cover = false
  let value = if is_async || is_generator || kind != Init {
    ignore(self.expect(LeftParen, "'(' to start method parameters"))
    recovered = true
    let end = self.property_tail(key.end)
    let span : @source.Span = { start: key.end, end, }
    { id: self.builder.error_node(span), start: span.start, end, facts: 0U, }
  } else if self.current.kind == Colon {
    if !computed {
      prototype = self.prototype_key(key_token)
    }
    self.advance()
    self.expression(2)
  } else if !computed &&
    self.identifier_allowed(key_token) &&
    self.current.kind == Equals {
    shorthand = true
    initialized_cover = true
    if self.class_initializer != None {
      ignore(self.reference_facts(key_token))
    }
    let name = self.builder.identifier(key_token.span)
    self.advance()
    let right = self.expression(2)
    {
      id: self.builder.assignment(name, right.id, {
        start: key_token.span.start,
        end: right.end,
      }),
      start: key_token.span.start,
      end: right.end,
      facts: 0U,
    }
  } else if !computed &&
    self.identifier_allowed(key_token) &&
    self.current.kind is (Comma | RightBrace | Eof) {
    shorthand = true
    if self.class_initializer != None {
      ignore(self.reference_facts(key_token))
    }
    {
      id: self.builder.identifier(key_token.span),
      start: key_token.span.start,
      end: key_token.span.end,
      facts: 0U,
    }
  } else {
    self.error(InvalidObjectProperty, key_token.span)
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
    self.scratch_push(self.cover_errors, {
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
