///|
/// Stable mask for the regexp d flag.
pub const REGEXP_HAS_INDICES : UInt32 = 1U

///|
/// Stable mask for the regexp g flag.
pub const REGEXP_GLOBAL : UInt32 = 2U

///|
/// Stable mask for the regexp i flag.
pub const REGEXP_IGNORE_CASE : UInt32 = 4U

///|
/// Stable mask for the regexp m flag.
pub const REGEXP_MULTILINE : UInt32 = 8U

///|
/// Stable mask for the regexp s flag.
pub const REGEXP_DOT_ALL : UInt32 = 16U

///|
/// Stable mask for the regexp u flag.
pub const REGEXP_UNICODE : UInt32 = 32U

///|
/// Stable mask for the regexp v flag.
pub const REGEXP_UNICODE_SETS : UInt32 = 64U

///|
/// Stable mask for the regexp y flag.
pub const REGEXP_STICKY : UInt32 = 128U

///|
/// Inline raw regexp facts; pattern grammar belongs to the parser's regexp validator.
#valtype
priv struct ScannedRegExp {
  end : Int32
  body_end : Int32
  flags : UInt32
  mask : UInt32
  invalid_utf8 : Int32
  closed : Bool
  invalid_body : Bool
  invalid_flags : Bool
}

///|
/// Classify one case-sensitive ASCII regexp flag without allocating text.
///
/// Returns zero for every byte outside d/g/i/m/s/u/v/y. This does not validate
/// duplicates, u/v incompatibility, a source token or pattern grammar; those
/// checks belong to the scanner and the regexp validator respectively.
///
/// ```mbt check
/// test {
///   assert_eq(@lexer.regexp_flag(b'g'), @lexer.REGEXP_GLOBAL)
///   assert_eq(@lexer.regexp_flag(b'G'), 0U)
/// }
/// ```
#inline
pub fn regexp_flag(byte : Byte) -> UInt32 {
  match byte {
    b'd' => REGEXP_HAS_INDICES
    b'g' => REGEXP_GLOBAL
    b'i' => REGEXP_IGNORE_CASE
    b'm' => REGEXP_MULTILINE
    b's' => REGEXP_DOT_ALL
    b'u' => REGEXP_UNICODE
    b'v' => REGEXP_UNICODE_SETS
    b'y' => REGEXP_STICKY
    _ => 0U
  }
}

///|
/// Find a slash literal boundary while validating raw UTF-8 and the complete flag run.
fn regexp_scan(bytes : BytesView, start : Int32) -> ScannedRegExp {
  let mut end = start + 1
  let mut body_end = bytes.length()
  let mut flags = 0U
  let mut mask = 0U
  let mut invalid_utf8 = -1
  let mut closed = false
  let mut in_class = false
  let mut invalid_body = end < bytes.length() && bytes[end] == b'*'
  let mut invalid_flags = false
  while end < bytes.length() {
    let byte = bytes[end]
    if byte == b'\r' || byte == b'\n' {
      break
    }
    if byte == b'\\' {
      flags = flags | HAS_ESCAPE
      end += 1
      if end >= bytes.length() || bytes[end] == b'\r' || bytes[end] == b'\n' {
        break
      }
      let rune = @source.decode_rune(bytes, end)
      if rune.valid && line_terminator(rune.code) {
        break
      }
      if !rune.valid && invalid_utf8 < 0 {
        invalid_utf8 = end
      }
      end += rune.width
    } else if byte >= b'\x80' {
      let rune = @source.decode_rune(bytes, end)
      if rune.valid && line_terminator(rune.code) {
        break
      }
      if !rune.valid && invalid_utf8 < 0 {
        invalid_utf8 = end
      }
      end += rune.width
    } else if byte == b'/' && !in_class {
      body_end = end
      invalid_body = invalid_body || body_end == start + 1
      end += 1
      closed = true
      break
    } else {
      if byte == b'[' {
        in_class = true
      } else if byte == b']' {
        in_class = false
      }
      end += 1
    }
  }
  if closed {
    while end < bytes.length() {
      let byte = bytes[end]
      if identifier_byte(byte) {
        let bit = regexp_flag(byte)
        invalid_flags = invalid_flags || bit == 0U || (mask & bit) != 0U
        mask = mask | bit
        end += 1
      } else if byte == b'\\' {
        flags = flags | HAS_ESCAPE
        end = identifier_escape(bytes, end).end
        invalid_flags = true
      } else if byte >= b'\x80' {
        let rune = @source.decode_rune(bytes, end)
        if !rune.valid || !identifier_continue(rune.code) {
          break
        }
        end += rune.width
        invalid_flags = true
      } else {
        break
      }
    }
    if (mask & (REGEXP_UNICODE | REGEXP_UNICODE_SETS)) ==
      (REGEXP_UNICODE | REGEXP_UNICODE_SETS) {
      invalid_flags = true
    }
  }
  {
    end,
    body_end,
    flags,
    mask,
    invalid_utf8,
    closed,
    invalid_body,
    invalid_flags,
  }
}

///|
/// Scan raw regexp facts and report errors without building pattern/flag strings.
fn Scanner::regexp(self : Scanner) -> ScannedRegExp {
  let start = self.cursor
  let result = regexp_scan(self.bytes, start)
  self.cursor = result.end
  if result.invalid_utf8 >= 0 {
    self.error(InvalidUtf8, result.invalid_utf8, result.invalid_utf8 + 1)
  }
  if !result.closed {
    self.error(UnterminatedRegExp, start, result.end)
  } else if result.invalid_body {
    self.error(UnexpectedToken, start + 1, result.body_end)
  }
  if result.invalid_flags {
    self.error(InvalidRegExpFlags, result.body_end + 1, result.end)
  }
  result
}

///|
/// Owning raw pattern/flag views and a validated lexical flag mask.
///
/// The body excludes slash delimiters; pattern grammar is validated separately
/// in P2-06. u/v, duplicates, unknown/escaped flags and source encoding have been
/// checked. Both byte views retain their immutable source buffer.
#valtype
pub struct RegExpParts {
  pattern : BytesView
  flags : BytesView
  mask : UInt32
}

///|
/// Checked raw regexp-part failures; offsets are relative to the entire token.
#derive(Debug, Eq)
pub(all) suberror RegExpError {
  InvalidToken
  InvalidLiteral(Int32)
  InvalidFlags(Int32)
  InvalidUtf8(Int32)
}

///|
/// Return validated raw regexp slices without trusting a forgeable token's flags.
pub fn Token::regexp_parts(
  self : Token,
  source : @source.SourceText,
) -> RegExpParts raise RegExpError {
  if self.kind != RegExpLiteral || !self.is_valid(source) {
    raise InvalidToken
  }
  let raw = source.slice(self.span).unwrap()
  if raw.length() < 3 || raw[0] != b'/' {
    raise InvalidLiteral(0)
  }
  let scanned = regexp_scan(raw, 0)
  if scanned.invalid_utf8 >= 0 {
    raise InvalidUtf8(scanned.invalid_utf8)
  }
  if !scanned.closed || scanned.invalid_body {
    raise InvalidLiteral(if scanned.invalid_body { 1 } else { scanned.end })
  }
  if scanned.invalid_flags {
    raise InvalidFlags(scanned.body_end + 1)
  }
  if scanned.end != raw.length() {
    let rune = @source.decode_rune(raw, scanned.end)
    if !rune.valid {
      raise InvalidUtf8(scanned.end)
    }
    raise InvalidLiteral(scanned.end)
  }
  {
    pattern: raw[1:scanned.body_end],
    flags: raw[scanned.body_end + 1:scanned.end],
    mask: scanned.mask,
  }
}
