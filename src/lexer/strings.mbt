///|
/// Inline string scan result; cooked units are never built by the scanner.
#valtype
priv struct ScannedString {
  kind : TokenKind
  flags : UInt32
}

///|
/// Skip complete words of raw ASCII before the first byte needing string logic.
#inline(never)
#warnings("-alert_experimental")
fn string_ascii_end(bytes : BytesView, start : Int32, quote : Byte) -> Int32 {
  let quote_word = quote.to_uint64() * 0x0101010101010101UL
  let length = bytes.length()
  let mut cursor = start
  while length - cursor >= 8 {
    let word = bytes.unsafe_extract_uint64_le_aligned(cursor)
    let stops = (word & ASCII_HIGH_BITS) |
      zero_byte_candidates(word ^ quote_word) |
      zero_byte_candidates(word ^ 0x5c5c5c5c5c5c5c5cUL) |
      zero_byte_candidates(word ^ 0x0a0a0a0a0a0a0a0aUL) |
      zero_byte_candidates(word ^ 0x0d0d0d0d0d0d0d0dUL)
    if stops != 0UL {
      return cursor + stops.ctz() / 8
    }
    cursor += 8
  }
  cursor
}

///|
/// Scan raw quotes, escapes and UTF-8; unescaped LF/CR stop before the next token.
fn Scanner::string(self : Scanner) -> ScannedString {
  let use_bulk = self.bulk_policy == Simd
  let start = self.cursor
  let quote = self.bytes[self.cursor]
  let length = self.bytes.length()
  self.cursor += 1
  if !use_bulk &&
    length - self.cursor >= 8 &&
    self.bytes.unsafe_get(self.cursor) < b'\x80' {
    self.cursor = string_ascii_end(self.bytes, self.cursor, quote)
  }
  let mut flags = 0U
  let mut valid = true
  let mut closed = false
  while self.cursor < length {
    let byte = self.bytes[self.cursor]
    if byte == quote {
      self.cursor += 1
      closed = true
      break
    }
    if byte == b'\r' || byte == b'\n' {
      break
    }
    if byte == b'\\' {
      let escape_start = self.cursor
      flags = flags | HAS_ESCAPE
      if length - self.cursor == 1 {
        self.cursor += 1
        break
      }
      let escape = literal_escape(self.bytes, self.cursor)
      flags = flags | escape.flags
      self.cursor = escape.end
      if !escape.valid {
        valid = false
        if escape.utf8_error {
          self.error(InvalidUtf8, escape_start + 1, escape.end)
        } else {
          self.error(InvalidStringEscape, escape_start, escape.end)
        }
      }
    } else if byte >= b'\x80' {
      let rune = self.rune()
      valid = valid && rune.valid
      self.cursor += rune.width
    } else {
      self.cursor = if use_bulk {
        self.ascii_end(
          if quote == b'\'' {
            SingleString
          } else {
            DoubleString
          },
          self.cursor + 1,
        )
      } else {
        self.cursor + 1
      }
    }
  }
  if !closed {
    self.error(UnterminatedString, start, self.cursor)
  }
  { kind: if valid && closed { StringLiteral } else { Unknown }, flags, }
}
