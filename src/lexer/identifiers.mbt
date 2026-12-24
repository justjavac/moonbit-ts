///|
#valtype
priv struct IdentifierEscape {
  code : UInt32
  end : Int32
  valid : Bool
  braced : Bool
}

///|
#valtype
priv struct ScannedName {
  kind : TokenKind
  flags : UInt32
}

///|
fn hex_digit(byte : Byte) -> Int32 {
  match byte {
    b'0'..<=b'9' => byte.to_int() - 48
    b'a'..<=b'f' => byte.to_int() - 87
    b'A'..<=b'F' => byte.to_int() - 55
    _ => -1
  }
}

///|
/// Consume only ASCII escape syntax; an unexpected byte is left for normal scanning.
fn identifier_escape(bytes : BytesView, start : Int32) -> IdentifierEscape {
  let mut end = start + 1
  if end >= bytes.length() || bytes[end] != b'u' {
    return { code: 0U, end, valid: false, braced: false, }
  }
  end += 1
  let braced = end < bytes.length() && bytes[end] == b'{'
  if braced {
    end += 1
  }
  let mut code = 0U
  let mut digits = 0
  let mut overflow = false
  while end < bytes.length() && (braced || digits < 4) {
    let digit = hex_digit(bytes[end])
    if digit < 0 {
      break
    }
    if code > 0x10ffffU >> 4 {
      overflow = true
    }
    code = if overflow {
      0x110000U
    } else {
      (code << 4) | digit.reinterpret_as_uint()
    }
    if code > 0x10ffffU {
      overflow = true
    }
    digits += 1
    end += 1
  }
  let closed = if braced {
    if end < bytes.length() && bytes[end] == b'}' {
      end += 1
      true
    } else {
      false
    }
  } else {
    digits == 4
  }
  {
    code,
    end,
    braced,
    valid: closed &&
    digits > 0 &&
    !overflow &&
    !(code >= 0xd800U && code <= 0xdfffU),
  }
}

///|
/// Append a validated scalar directly as UTF-8, without a temporary String.
fn write_identifier_scalar(buffer : @buffer.Buffer, code : UInt32) -> Unit {
  if code < 0x80U {
    buffer.write_byte(code.to_byte())
  } else if code < 0x800U {
    buffer.write_byte((0xc0U | (code >> 6)).to_byte())
    buffer.write_byte((0x80U | (code & 63U)).to_byte())
  } else if code < 0x10000U {
    buffer.write_byte((0xe0U | (code >> 12)).to_byte())
    buffer.write_byte((0x80U | ((code >> 6) & 63U)).to_byte())
    buffer.write_byte((0x80U | (code & 63U)).to_byte())
  } else {
    buffer.write_byte((0xf0U | (code >> 18)).to_byte())
    buffer.write_byte((0x80U | ((code >> 12) & 63U)).to_byte())
    buffer.write_byte((0x80U | ((code >> 6) & 63U)).to_byte())
    buffer.write_byte((0x80U | (code & 63U)).to_byte())
  }
}

///|
/// Checked raw-name decoding failures; offsets are relative to the name view.
#derive(Debug, Eq)
pub(all) suberror IdentifierError {
  InvalidToken
  InvalidIdentifier(Int32)
  InvalidEscape(Int32)
}

///|
fn normalized_identifier(raw : BytesView) -> BytesView raise IdentifierError {
  if raw.length() == 0 {
    raise InvalidIdentifier(0)
  }
  let mut buffer : @buffer.Buffer? = None
  let mut offset = 0
  let mut first = true
  while offset < raw.length() {
    let start = offset
    if raw[offset] == b'\\' {
      let escape = identifier_escape(raw, offset)
      if !escape.valid {
        raise InvalidEscape(offset)
      }
      if !(if first {
          identifier_start(escape.code)
        } else {
          identifier_continue(escape.code)
        }) {
        raise InvalidIdentifier(offset)
      }
      let output = match buffer {
        Some(output) => output
        None => {
          let output = @buffer.Buffer()
          output.write_bytesview(raw[:offset])
          buffer = Some(output)
          output
        }
      }
      write_identifier_scalar(output, escape.code)
      offset = escape.end
    } else {
      let rune = @source.decode_rune(raw, offset)
      if !rune.valid ||
        !(if first {
          identifier_start(rune.code)
        } else {
          identifier_continue(rune.code)
        }) {
        raise InvalidIdentifier(offset)
      }
      offset += rune.width
      if buffer is Some(output) {
        output.write_bytesview(raw[start:offset])
      }
    }
    first = false
  }
  match buffer {
    None => raw
    Some(output) => output.to_bytes()[:]
  }
}

///|
/// Return validated canonical identifier UTF-8 from an owning source snapshot.
///
/// IdentifierName keywords and PrivateIdentifier are accepted; a private name's
/// leading # is omitted. Plain spelling returns a retained source view; escape
/// spelling allocates decoded bytes only on request. No NFC/NFKC normalization
/// occurs. This checks spelling independently of forgeable flags/bounds; binding
/// restrictions remain parser/semantic work. Error offsets exclude private #.
pub fn Token::identifier_text(
  self : Token,
  source : @source.SourceText,
) -> BytesView raise IdentifierError {
  if !self.is_valid(source) ||
    !(self.kind.is_identifier_name() || self.kind == PrivateIdentifier) {
    raise InvalidToken
  }
  let raw = source.slice(self.span).unwrap()
  let raw = if self.kind == PrivateIdentifier {
    if raw.length() < 2 || raw[0] != b'#' {
      raise InvalidToken
    }
    raw[1:]
  } else {
    raw
  }
  normalized_identifier(raw)
}

///|
/// Scan source spelling; only escaped keywords need temporary canonical bytes.
fn Scanner::identifier(self : Scanner, private~ : Bool) -> ScannedName {
  let use_bulk = self.bulk_policy == Simd
  let start = self.cursor
  if private {
    self.cursor += 1
  }
  let content_start = self.cursor
  let mut first = true
  let bytes = self.bytes
  let length = bytes.length()
  if !use_bulk &&
    content_start < length &&
    (ascii_flags(bytes.unsafe_get(content_start)) & ASCII_ID_START) != 0U {
    // Ordinary names can skip escape decoding and Unicode classification.
    let end = for pos = content_start + 1; pos < length; pos = pos + 1 {
      if !identifier_byte(bytes.unsafe_get(pos)) {
        break pos
      }
    } nobreak {
      length
    }
    self.cursor = end
    if end == length ||
      ({
        let next = bytes.unsafe_get(end)
        next < b'\x80' && next != b'\\'
      }) {
      let kind = if private {
        PrivateIdentifier
      } else {
        keyword(bytes[start:end]).unwrap_or(Identifier)
      }
      return { kind, flags: 0U, }
    }
    first = false
  }
  let mut valid = true
  let mut flags = 0U
  let mut output : @buffer.Buffer? = None
  while self.cursor < self.bytes.length() {
    let before = self.cursor
    let byte = self.bytes[self.cursor]
    if byte == b'\\' {
      let escape = identifier_escape(self.bytes, self.cursor)
      flags = flags | HAS_ESCAPE
      if escape.braced {
        flags = flags | BRACED_UNICODE_ESCAPE
      }
      if !escape.valid ||
        !(if first {
          identifier_start(escape.code)
        } else {
          identifier_continue(escape.code)
        }) {
        self.error(InvalidIdentifierEscape, before, escape.end)
        valid = false
      } else if !private {
        let buffer = match output {
          Some(buffer) => buffer
          None => {
            let buffer = @buffer.Buffer()
            buffer.write_bytesview(self.bytes[content_start:before])
            output = Some(buffer)
            buffer
          }
        }
        write_identifier_scalar(buffer, escape.code)
      }
      self.cursor = escape.end
      first = false
    } else if byte < b'\x80' {
      let allowed = if first {
        (byte >= b'a' && byte <= b'z') ||
        (byte >= b'A' && byte <= b'Z') ||
        byte == b'_' ||
        byte == b'$'
      } else {
        identifier_byte(byte)
      }
      if !allowed {
        break
      }
      self.cursor = if use_bulk {
        self.ascii_end(Identifier, self.cursor + 1)
      } else {
        self.cursor + 1
      }
      if output is Some(buffer) {
        if use_bulk {
          buffer.write_bytesview(self.bytes[before:self.cursor])
        } else {
          buffer.write_byte(byte)
        }
      }
      first = false
    } else {
      let rune = @source.decode_rune(self.bytes, self.cursor)
      if !rune.valid {
        if !first {
          break
        }
        self.error(InvalidUtf8, before, before + rune.width)
        self.cursor += rune.width
        first = false
        valid = false
        break
      } else if !(if first {
          identifier_start(rune.code)
        } else {
          identifier_continue(rune.code)
        }) {
        if !first {
          break
        }
        self.error(InvalidIdentifier, before, before + rune.width)
        self.cursor += rune.width
        first = false
        valid = false
        break
      }
      self.cursor += rune.width
      if output is Some(buffer) {
        buffer.write_bytesview(self.bytes[before:self.cursor])
      }
      first = false
    }
  }
  if first {
    self.error(InvalidIdentifier, start, self.cursor)
    valid = false
  }
  let kind : TokenKind = if !valid {
    Unknown
  } else if private {
    PrivateIdentifier
  } else {
    let name = match output {
      Some(buffer) => buffer.to_bytes()[:]
      None => self.bytes[start:self.cursor]
    }
    keyword(name).unwrap_or(Identifier)
  }
  { kind, flags, }
}
