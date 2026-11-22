///|
/// Inline string scan result; cooked units are never built by the scanner.
#valtype
priv struct ScannedString {
  kind : TokenKind
  flags : UInt32
}

///|
/// Scan raw quotes, escapes and UTF-8; unescaped LF/CR stop before the next token.
fn Scanner::string(self : Scanner) -> ScannedString {
  let use_bulk = self.bulk_policy == Simd
  let start = self.cursor
  let quote = self.bytes[self.cursor]
  let length = self.bytes.length()
  self.cursor += 1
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
