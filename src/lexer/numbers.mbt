///|
/// Inline numeric scan result; raw spelling stays in the token's source span.
#valtype
priv struct ScannedNumber {
  kind : TokenKind
  flags : UInt32
}

///|
/// Inline digit-run facts, including Annex B octal classification.
#valtype
priv struct ScannedDigits {
  count : Int32
  flags : UInt32
  valid : Bool
  only_octal : Bool
}

///|
/// Test an ASCII digit without converting the source to text.
#inline
fn radix_digit(byte : Byte, radix : Int32) -> Bool {
  if radix == 10 {
    byte >= b'0' && byte <= b'9'
  } else {
    let digit = hex_digit(byte)
    digit >= 0 && digit < radix
  }
}

///|
/// Consume a digit/separator run and validate every separator's two neighbors.
fn Scanner::number_digits(
  self : Scanner,
  radix : Int32,
  separators : Bool,
) -> ScannedDigits {
  let mut count = 0
  let mut flags = 0U
  let mut valid = true
  let mut previous_digit = false
  let mut only_octal = true
  while self.cursor < self.bytes.length() {
    let byte = self.bytes[self.cursor]
    if radix_digit(byte, radix) {
      count += 1
      previous_digit = true
      only_octal = only_octal && byte >= b'0' && byte <= b'7'
      self.cursor += 1
    } else if byte == b'_' {
      flags = flags | NUMERIC_SEPARATOR
      if !separators ||
        !previous_digit ||
        self.cursor + 1 >= self.bytes.length() ||
        !radix_digit(self.bytes[self.cursor + 1], radix) {
        valid = false
      }
      previous_digit = false
      self.cursor += 1
    } else {
      break
    }
  }
  { count, flags, valid, only_octal, }
}

///|
/// Recover an illegal immediately following identifier/digit without eating delimiters.
fn Scanner::number_suffix(self : Scanner) -> Bool {
  if self.cursor >= self.bytes.length() {
    return false
  }
  let byte = self.bytes[self.cursor]
  let forbidden = if byte < b'\x80' {
    identifier_byte(byte) || byte == b'\\'
  } else {
    let rune = @source.decode_rune(self.bytes, self.cursor)
    rune.valid && identifier_start(rune.code)
  }
  if !forbidden {
    return false
  }
  while self.cursor < self.bytes.length() {
    let byte = self.bytes[self.cursor]
    if identifier_byte(byte) {
      self.cursor += 1
    } else if byte == b'\\' {
      self.cursor = identifier_escape(self.bytes, self.cursor).end
    } else if byte >= b'\x80' {
      let rune = @source.decode_rune(self.bytes, self.cursor)
      if !rune.valid || !identifier_continue(rune.code) {
        break
      }
      self.cursor += rune.width
    } else {
      break
    }
  }
  true
}

///|
/// Scan ECMA decimal/radix/BigInt spelling and preserve legacy/separator flags.
fn Scanner::number(self : Scanner) -> ScannedNumber {
  let start = self.cursor
  let length = self.bytes.length()
  let mut flags = 0U
  let mut valid = true
  let mut decimal = true
  let mut leading_zero = false
  let mut fraction = false
  let mut exponent = false
  let mut bigint = false
  if self.bytes[self.cursor] == b'.' {
    self.cursor += 1
    fraction = true
    let digits = self.number_digits(10, true)
    flags = flags | digits.flags
    valid = digits.valid && digits.count > 0
  } else if self.bytes[self.cursor] == b'0' {
    self.cursor += 1
    let radix = if self.cursor < length {
      match self.bytes[self.cursor] {
        b'x' | b'X' => 16
        b'o' | b'O' => 8
        b'b' | b'B' => 2
        _ => 0
      }
    } else {
      0
    }
    if radix != 0 {
      decimal = false
      self.cursor += 1
      let digits = self.number_digits(radix, true)
      flags = flags | digits.flags
      valid = digits.valid && digits.count > 0
    } else if self.cursor < length &&
      (
        radix_digit(self.bytes[self.cursor], 10) ||
        self.bytes[self.cursor] == b'_'
      ) {
      let digits = self.number_digits(10, false)
      flags = flags | digits.flags
      valid = digits.valid
      leading_zero = true
      if digits.only_octal {
        flags = flags | LEGACY_OCTAL
        decimal = false
      } else {
        flags = flags | LEGACY_NON_OCTAL_DECIMAL
      }
    }
  } else {
    let digits = self.number_digits(10, true)
    flags = flags | digits.flags
    valid = digits.valid
  }
  if decimal {
    if !fraction && self.cursor < length && self.bytes[self.cursor] == b'.' {
      self.cursor += 1
      fraction = true
      let digits = self.number_digits(10, true)
      flags = flags | digits.flags
      valid = valid && digits.valid
    }
    if self.cursor < length &&
      (self.bytes[self.cursor] == b'e' || self.bytes[self.cursor] == b'E') {
      self.cursor += 1
      exponent = true
      if self.cursor < length &&
        (self.bytes[self.cursor] == b'+' || self.bytes[self.cursor] == b'-') {
        self.cursor += 1
      }
      let digits = self.number_digits(10, true)
      flags = flags | digits.flags
      valid = valid && digits.valid && digits.count > 0
    }
  }
  if self.cursor < length && self.bytes[self.cursor] == b'n' {
    self.cursor += 1
    bigint = true
    valid = valid && !fraction && !exponent && !leading_zero
  }
  if self.number_suffix() {
    valid = false
  }
  if !valid {
    self.error(InvalidNumber, start, self.cursor)
  }
  {
    kind: if !valid {
      Unknown
    } else if bigint {
      BigIntLiteral
    } else {
      NumericLiteral
    },
    flags,
  }
}
