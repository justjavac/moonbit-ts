///|
/// Scan a raw JSX name; keywords stay names, hyphens extend IdentifierPart, escapes fail.
fn Scanner::jsx_identifier(self : Scanner) -> TokenKind {
  let use_bulk = self.bulk_policy == Simd
  let mut first = true
  while self.cursor < self.bytes.length() {
    let byte = self.bytes[self.cursor]
    let (code, width, valid) = if byte < b'\x80' {
      (byte.to_uint(), 1, true)
    } else {
      let rune = @source.decode_rune(self.bytes, self.cursor)
      (rune.code, rune.width, rune.valid)
    }
    let allowed = if first {
      valid && identifier_start(code)
    } else {
      byte == b'-' || (valid && identifier_continue(code))
    }
    if !allowed {
      if first {
        self.error(
          if valid {
            InvalidIdentifier
          } else {
            InvalidUtf8
          },
          self.cursor,
          self.cursor + width,
        )
        self.cursor += width
        return Unknown
      }
      break
    }
    self.cursor += width
    if use_bulk && byte < b'\x80' {
      self.cursor = self.ascii_end(JsxName, self.cursor)
    }
    first = false
  }
  JsxIdentifier
}

///|
/// Preserve all JSX text whitespace/comments and stop at structural delimiters.
fn Scanner::jsx_text(self : Scanner) -> ScannedString {
  let use_bulk = self.bulk_policy == Simd
  let start = self.cursor
  let mut flags = 0U
  let mut valid = true
  while self.cursor < self.bytes.length() {
    let byte = self.bytes[self.cursor]
    if byte == b'<' || byte == b'{' || byte == b'>' || byte == b'}' {
      break
    }
    if byte == b'&' {
      let entity = jsx_entity_at(self.bytes, self.cursor)
      if entity.valid {
        flags = flags | HAS_ENTITY
        self.cursor = entity.end
        continue
      }
    }
    if byte < b'\x80' {
      self.cursor += 1
      if use_bulk {
        self.cursor = self.ascii_end(JsxText, self.cursor)
      }
    } else {
      let rune = self.rune()
      valid = valid && rune.valid
      self.cursor += rune.width
    }
  }
  if self.cursor == start {
    let byte = self.bytes[self.cursor]
    self.cursor += 1
    return {
      kind: match byte {
        b'<' => LessThan
        b'{' => LeftBrace
        _ => {
          self.error(InvalidJsxText, start, self.cursor)
          Unknown
        }
      },
      flags,
    }
  }
  { kind: if valid { JsxText } else { Unknown }, flags, }
}

///|
/// Scan a JSX attribute with literal backslashes and line breaks, retaining raw quotes.
fn Scanner::jsx_attribute(self : Scanner) -> ScannedString {
  let use_bulk = self.bulk_policy == Simd
  let start = self.cursor
  let quote = self.bytes[self.cursor]
  self.cursor += 1
  let mut flags = JSX_ATTRIBUTE
  let mut valid = true
  let mut closed = false
  while self.cursor < self.bytes.length() {
    let byte = self.bytes[self.cursor]
    if byte == quote {
      self.cursor += 1
      closed = true
      break
    }
    if byte == b'&' {
      let entity = jsx_entity_at(self.bytes, self.cursor)
      if entity.valid {
        flags = flags | HAS_ENTITY
        self.cursor = entity.end
        continue
      }
    }
    if byte < b'\x80' {
      self.cursor += 1
      if use_bulk {
        self.cursor = self.ascii_end(
          if quote == b'\'' {
            SingleJsxAttribute
          } else {
            DoubleJsxAttribute
          },
          self.cursor,
        )
      }
    } else {
      let rune = self.rune()
      valid = valid && rune.valid
      self.cursor += rune.width
    }
  }
  if !closed {
    self.error(UnterminatedString, start, self.cursor)
  }
  { kind: if closed && valid { StringLiteral } else { Unknown }, flags, }
}

///|
/// Return a validated raw JSX name with hyphens and no escape/normalization.
pub fn Token::jsx_name(
  self : Token,
  source : @source.SourceText,
) -> BytesView raise IdentifierError {
  if self.kind != JsxIdentifier || !self.is_valid(source) {
    raise InvalidToken
  }
  let raw = source.slice(self.span).unwrap()
  let mut offset = 0
  while offset < raw.length() {
    let rune = @source.decode_rune(raw, offset)
    if !rune.valid ||
      !(if offset == 0 {
        identifier_start(rune.code)
      } else {
        raw[offset] == b'-' || identifier_continue(rune.code)
      }) {
      raise InvalidIdentifier(offset)
    }
    offset += rune.width
  }
  raw
}

///|
/// Validate JSX text or quoted content without treating escapes as JavaScript escapes.
fn checked_jsx(
  token : Token,
  source : @source.SourceText,
  attribute : Bool,
) -> BytesView raise LiteralError {
  if !token.is_valid(source) ||
    (if attribute {
      token.kind != StringLiteral || (token.flags & JSX_ATTRIBUTE) == 0U
    } else {
      token.kind != JsxText
    }) {
    raise InvalidToken
  }
  let raw = source.slice(token.span).unwrap()
  let content = if attribute {
    if raw.length() < 2 ||
      !(raw[0] == b'\'' || raw[0] == b'"') ||
      raw[raw.length() - 1] != raw[0] {
      raise InvalidLiteral(0)
    }
    raw[1:raw.length() - 1]
  } else {
    raw
  }
  let mut offset = 0
  while offset < content.length() {
    let byte = content[offset]
    if (attribute && byte == raw[0]) ||
      (
        !attribute &&
        (byte == b'<' || byte == b'>' || byte == b'{' || byte == b'}')
      ) {
      raise InvalidLiteral(offset + (if attribute { 1 } else { 0 }))
    }
    let rune = @source.decode_rune(content, offset)
    if !rune.valid {
      raise InvalidUtf8(offset + (if attribute { 1 } else { 0 }))
    }
    offset += rune.width
  }
  content
}

///|
/// Decode JSX text entities to immutable UTF-16 units, preserving source whitespace.
///
/// Unknown/malformed/out-of-range references remain literal. Child whitespace
/// lowering belongs to P5; this method does not trim or collapse lines.
pub fn Token::jsx_text(
  self : Token,
  source : @source.SourceText,
) -> CookedText raise LiteralError {
  decode_jsx(checked_jsx(self, source, false))
}

///|
/// Decode quoted JSX attribute entities; backslashes and newlines stay literal.
pub fn Token::jsx_attribute_text(
  self : Token,
  source : @source.SourceText,
) -> CookedText raise LiteralError {
  decode_jsx(checked_jsx(self, source, true))
}
