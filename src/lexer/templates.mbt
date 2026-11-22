///|
/// Inline template region facts, with source errors separate from invalid escapes.
#valtype
priv struct ScannedTemplate {
  kind : TokenKind
  flags : UInt32
  end : Int32
  content_start : Int32
  content_end : Int32
  invalid_utf8 : Int32
  closed : Bool
}

///|
/// Scan after a backtick or substitution-closing brace without allocating text.
fn template_scan(
  bytes : BytesView,
  start : Int32,
  tail : Bool,
) -> ScannedTemplate {
  let content_start = start + 1
  let mut end = content_start
  let mut content_end = bytes.length()
  let mut kind : TokenKind = Unknown
  let mut flags = 0U
  let mut invalid_utf8 = -1
  let mut closed = false
  while end < bytes.length() {
    let byte = bytes[end]
    if byte == b'`' {
      content_end = end
      end += 1
      kind = if tail { TemplateTail } else { NoSubstitutionTemplate }
      closed = true
      break
    }
    if byte == b'$' && end + 1 < bytes.length() && bytes[end + 1] == b'{' {
      content_end = end
      end += 2
      kind = if tail { TemplateMiddle } else { TemplateHead }
      closed = true
      break
    }
    if byte == b'\\' {
      let escape_start = end
      let escape = literal_escape(bytes, end)
      flags = flags |
        (
          escape.flags &
          (HAS_ESCAPE | BRACED_UNICODE_ESCAPE | LINE_CONTINUATION)
        )
      if escape.utf8_error {
        if invalid_utf8 < 0 {
          invalid_utf8 = escape_start + 1
        }
      } else if !escape.valid ||
        (escape.flags & (LEGACY_OCTAL_ESCAPE | LEGACY_NON_OCTAL_ESCAPE)) != 0U {
        flags = flags | INVALID_ESCAPE
      }
      end = escape.end
    } else if byte >= b'\x80' {
      let rune = @source.decode_rune(bytes, end)
      if !rune.valid && invalid_utf8 < 0 {
        invalid_utf8 = end
      }
      end += rune.width
    } else {
      end += 1
    }
  }
  { kind, flags, end, content_start, content_end, invalid_utf8, closed, }
}

///|
/// Preserve invalid escape markers for tagged grammar while reporting source/EOF errors.
fn Scanner::template(self : Scanner, tail : Bool) -> ScannedTemplate {
  let start = self.cursor
  let result = template_scan(self.bytes, start, tail)
  self.cursor = result.end
  if result.invalid_utf8 >= 0 {
    self.error(InvalidUtf8, result.invalid_utf8, result.invalid_utf8 + 1)
  }
  if !result.closed {
    self.error(UnterminatedTemplate, start, result.end)
  }
  result
}

///|
/// Recognize the four template token roles, independent of spelling flags.
fn template_kind(kind : TokenKind) -> Bool {
  match kind {
    NoSubstitutionTemplate | TemplateHead | TemplateMiddle | TemplateTail =>
      true
    _ => false
  }
}

///|
/// An owning source-content view plus independently checked lexical markers.
#valtype
priv struct TemplateView {
  content : BytesView
  flags : UInt32
}

///|
/// Validate complete token delimiters, role and encoding before exposing content.
fn checked_template(
  token : Token,
  source : @source.SourceText,
) -> TemplateView raise LiteralError {
  if !template_kind(token.kind) || !token.is_valid(source) {
    raise InvalidToken
  }
  let raw = source.slice(token.span).unwrap()
  let tail = token.kind == TemplateMiddle || token.kind == TemplateTail
  if raw.length() < 2 || raw[0] != (if tail { b'}' } else { b'`' }) {
    raise InvalidLiteral(0)
  }
  let scanned = template_scan(raw, 0, tail)
  if scanned.invalid_utf8 >= 0 {
    raise InvalidUtf8(scanned.invalid_utf8)
  }
  if !scanned.closed ||
    scanned.end != raw.length() ||
    scanned.kind != token.kind {
    raise InvalidLiteral(scanned.end)
  }
  {
    content: raw[scanned.content_start:scanned.content_end],
    flags: scanned.flags,
  }
}

///|
/// Decode a checked template's TV or TRV, normalizing CR/CRLF to LF in both.
fn decode_template(content : BytesView, raw : Bool) -> CookedText {
  let units : Array[UInt16] = Array(
    capacity=if content.length() <= 64 { content.length() } else { 64 },
  )
  let mut offset = 0
  while offset < content.length() {
    let byte = content[offset]
    if !raw && byte == b'\\' {
      let escape = literal_escape(content, offset)
      if escape.produces_value {
        append_literal_code(units, escape.code)
      }
      offset = escape.end
    } else if byte == b'\r' {
      units.push(10)
      offset += 1
      if offset < content.length() && content[offset] == b'\n' {
        offset += 1
      }
    } else if byte < b'\x80' {
      units.push(byte.to_uint16())
      offset += 1
    } else {
      let rune = @source.decode_rune(content, offset)
      append_literal_code(units, rune.code)
      offset += rune.width
    }
  }
  CookedText(units)
}

///|
/// Return exact source bytes between template delimiters, preserving CR and escapes.
pub fn Token::template_source(
  self : Token,
  source : @source.SourceText,
) -> BytesView raise LiteralError {
  checked_template(self, source).content
}

///|
/// Return template TV as UTF-16 units, or None for a tagged invalid escape.
///
/// None denotes the JavaScript undefined cooked value; it is not a source UTF-8,
/// delimiter or token-role error. Those remain checked LiteralError failures.
/// CR/CRLF normalize to LF; escapes and continuations follow template grammar.
pub fn Token::template_text(
  self : Token,
  source : @source.SourceText,
) -> CookedText? raise LiteralError {
  let view = checked_template(self, source)
  if (view.flags & INVALID_ESCAPE) != 0U {
    None
  } else {
    Some(decode_template(view.content, false))
  }
}

///|
/// Return template TRV units with escapes preserved and CR/CRLF normalized to LF.
pub fn Token::template_raw_text(
  self : Token,
  source : @source.SourceText,
) -> CookedText raise LiteralError {
  decode_template(checked_template(self, source).content, true)
}

///|
/// Rescan only the latest RightBrace as a substitution middle/tail, preserving trivia.
pub fn Scanner::rescan_template(self : Scanner, token : Token) -> Token? {
  if token.kind != RightBrace {
    return None
  }
  if self.rescan(token, TemplateTail) {
    Some(self.peek_token)
  } else {
    None
  }
}
