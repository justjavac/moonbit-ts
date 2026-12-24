///|
/// Immutable JS UTF-16 units; surrogate code units are retained exactly.
#derive(Debug, Eq, Hash)
pub struct CookedText(Array[UInt16])

///|
/// Return an owning read-only view; callers cannot mutate the cached value.
pub fn CookedText::units(self : CookedText) -> ArrayView[UInt16] {
  self.0[:]
}

///|
/// Count UTF-16 code units, including each half of a surrogate pair.
pub fn CookedText::length(self : CookedText) -> Int32 {
  self.0.length()
}

///|
/// Checked cooked-literal errors; offsets are relative to the entire raw token.
#derive(Debug, Eq)
pub(all) suberror LiteralError {
  InvalidToken
  InvalidLiteral(Int32)
  InvalidEscape(Int32)
  InvalidUtf8(Int32)
}

///|
/// Validate quoted raw spelling independently of externally forgeable token flags.
fn cooked_string(raw : BytesView) -> CookedText raise LiteralError {
  if raw.length() < 2 ||
    !(raw[0] == b'\'' || raw[0] == b'"') ||
    raw[raw.length() - 1] != raw[0] {
    raise InvalidLiteral(0)
  }
  let end = raw.length() - 1
  let units : Array[UInt16] = Array(
    capacity=if end <= 65 { end - 1 } else { 64 },
  )
  let mut offset = 1
  while offset < end {
    let byte = raw[offset]
    if byte == raw[0] || byte == b'\r' || byte == b'\n' {
      raise InvalidLiteral(offset)
    }
    if byte == b'\\' {
      let escape = literal_escape(raw, offset)
      if escape.utf8_error {
        raise InvalidUtf8(offset + 1)
      }
      if !escape.valid || escape.end > end {
        raise InvalidEscape(offset)
      }
      if escape.produces_value {
        append_literal_code(units, escape.code)
      }
      offset = escape.end
    } else if byte < b'\x80' {
      units.push(byte.to_uint16())
      offset += 1
    } else {
      let rune = @source.decode_rune(raw, offset)
      if !rune.valid {
        raise InvalidUtf8(offset)
      }
      append_literal_code(units, rune.code)
      offset += rune.width
    }
  }
  CookedText(units)
}

///|
/// Decode a validated raw string on request, retaining JS UTF-16 code-unit semantics.
///
/// Plain ASCII copies bytes directly to UInt16 without a Char/String intermediate;
/// other characters use the shared strict source decoder. Escaped surrogates are
/// legal units even though raw UTF-8 encodings of surrogates are invalid. This
/// method does not check parser strict-mode restrictions on Annex B escapes.
pub fn Token::string_text(
  self : Token,
  source : @source.SourceText,
) -> CookedText raise LiteralError {
  if self.kind != StringLiteral ||
    (self.flags & JSX_ATTRIBUTE) != 0U ||
    !self.is_valid(source) {
    raise InvalidToken
  }
  cooked_string(source.slice(self.span).unwrap())
}

///|
/// Inline source-span/role/flavor key keeps distinct literal value semantics apart.
#valtype
#derive(Eq, Hash)
priv struct CookedKey {
  start : Int32
  end : Int32
  kind : TokenKind
  flavor : UInt32
}

///|
/// Build one value key without allocating a tuple or relying on token flags.
fn cooked_key(token : Token, flavor : UInt32) -> CookedKey {
  { start: token.span.start, end: token.span.end, kind: token.kind, flavor, }
}

///|
/// Owning source-local cache of requested tokens and equal UTF-16 values.
#warnings("-pub_struct_all_private")
pub struct CookedStore {
  priv source : @source.SourceText
  priv tokens : Map[CookedKey, CookedText?]
  priv values : Map[CookedText, CookedText]
}

///|
/// Create an empty on-demand store; scanner/parser never populate it implicitly.
pub fn CookedStore::CookedStore(source : @source.SourceText) -> CookedStore {
  { source, tokens: Map([]), values: Map([]), }
}

///|
/// Share an immutable decoded value by its complete UTF-16 code-unit content.
fn CookedStore::intern(self : CookedStore, decoded : CookedText) -> CookedText {
  match self.values.get(decoded) {
    Some(text) => text
    None => {
      self.values[decoded] = decoded
      decoded
    }
  }
}

///|
/// Decode once per raw span, then reuse one value for equal cooked code units.
///
/// The store owns its immutable source generation. A revised source needs its own
/// store; a retained CookedText/units view remains usable after the store is dropped.
/// Invalid tokens and decoding failures do not enter either cache. No Unicode
/// normalization occurs, and lone surrogate values compare by their exact units.
pub fn CookedStore::string_text(
  self : CookedStore,
  token : Token,
) -> CookedText raise LiteralError {
  if token.kind != StringLiteral ||
    (token.flags & JSX_ATTRIBUTE) != 0U ||
    !token.is_valid(self.source) {
    raise InvalidToken
  }
  let key = cooked_key(token, 0U)
  if self.tokens.get(key) is Some(Some(text)) {
    return text
  }
  let decoded = token.string_text(self.source)
  let canonical = self.intern(decoded)
  self.tokens[key] = Some(canonical)
  canonical
}

///|
/// Cache template TV, retaining None as the valid tagged undefined cooked value.
pub fn CookedStore::template_text(
  self : CookedStore,
  token : Token,
) -> CookedText? raise LiteralError {
  if !template_kind(token.kind) || !token.is_valid(self.source) {
    raise InvalidToken
  }
  let key = cooked_key(token, 1U)
  if self.tokens.get(key) is Some(value) {
    return value
  }
  let value = token.template_text(self.source).map(text => self.intern(text))
  self.tokens[key] = value
  value
}

///|
/// Cache template TRV separately from TV while sharing equal unit buffers.
pub fn CookedStore::template_raw_text(
  self : CookedStore,
  token : Token,
) -> CookedText raise LiteralError {
  if !template_kind(token.kind) || !token.is_valid(self.source) {
    raise InvalidToken
  }
  let key = cooked_key(token, 2U)
  if self.tokens.get(key) is Some(Some(text)) {
    return text
  }
  let text = self.intern(token.template_raw_text(self.source))
  self.tokens[key] = Some(text)
  text
}

///|
/// Cache validated JSX text entities without altering source whitespace.
pub fn CookedStore::jsx_text(
  self : CookedStore,
  token : Token,
) -> CookedText raise LiteralError {
  if token.kind != JsxText || !token.is_valid(self.source) {
    raise InvalidToken
  }
  let key = cooked_key(token, 3U)
  if self.tokens.get(key) is Some(Some(text)) {
    return text
  }
  let text = self.intern(token.jsx_text(self.source))
  self.tokens[key] = Some(text)
  text
}

///|
/// Cache quoted JSX attribute values separately from JavaScript string values.
pub fn CookedStore::jsx_attribute_text(
  self : CookedStore,
  token : Token,
) -> CookedText raise LiteralError {
  if token.kind != StringLiteral ||
    (token.flags & JSX_ATTRIBUTE) == 0U ||
    !token.is_valid(self.source) {
    raise InvalidToken
  }
  let key = cooked_key(token, 4U)
  if self.tokens.get(key) is Some(Some(text)) {
    return text
  }
  let text = self.intern(token.jsx_attribute_text(self.source))
  self.tokens[key] = Some(text)
  text
}

///|
/// Count cached token/role/value-flavor slots; TV and TRV occupy separate slots.
pub fn CookedStore::token_count(self : CookedStore) -> Int32 {
  self.tokens.length()
}

///|
/// Count unique UTF-16 values held by this source-local store.
pub fn CookedStore::value_count(self : CookedStore) -> Int32 {
  self.values.length()
}
