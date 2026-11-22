///|
/// Inline escape facts; source UTF-8 errors are distinct from escape syntax.
#valtype
priv struct LiteralEscape {
  code : UInt32
  end : Int32
  flags : UInt32
  valid : Bool
  produces_value : Bool
  utf8_error : Bool
}

///|
/// Decode a string escape without allocating text or rejecting surrogate code units.
fn literal_escape(bytes : BytesView, start : Int32) -> LiteralEscape {
  let mut end = start + 1
  let mut code = 0U
  let mut flags = HAS_ESCAPE
  let mut valid = true
  let mut produces_value = true
  let mut utf8_error = false
  if end >= bytes.length() {
    return {
      code,
      end,
      flags,
      valid: false,
      produces_value: false,
      utf8_error,
    }
  }
  let byte = bytes[end]
  if byte == b'u' || byte == b'x' {
    end += 1
    let braced = byte == b'u' && end < bytes.length() && bytes[end] == b'{'
    if braced {
      end += 1
      flags = flags | BRACED_UNICODE_ESCAPE
    }
    let required = if byte == b'x' { 2 } else { 4 }
    let mut digits = 0
    let mut overflow = false
    while end < bytes.length() && (braced || digits < required) {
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
      digits == required
    }
    valid = closed && digits > 0 && !overflow
  } else if byte >= b'0' && byte <= b'7' {
    let null_escape = byte == b'0' &&
      (end + 1 >= bytes.length() || !radix_digit(bytes[end + 1], 10))
    if null_escape {
      end += 1
    } else {
      flags = flags | LEGACY_OCTAL_ESCAPE
      let limit = if byte <= b'3' { 3 } else { 2 }
      let digits_start = end
      while end < bytes.length() &&
            end - digits_start < limit &&
            bytes[end] >= b'0' &&
            bytes[end] <= b'7' {
        code = (code << 3) | (bytes[end].to_uint() - 48U)
        end += 1
      }
    }
  } else if byte == b'8' || byte == b'9' {
    flags = flags | LEGACY_NON_OCTAL_ESCAPE
    code = byte.to_uint()
    end += 1
  } else if byte == b'\r' || byte == b'\n' {
    flags = flags | LINE_CONTINUATION
    produces_value = false
    end += 1
    if byte == b'\r' && end < bytes.length() && bytes[end] == b'\n' {
      end += 1
    }
  } else if byte >= b'\x80' {
    let rune = @source.decode_rune(bytes, end)
    code = rune.code
    valid = rune.valid
    utf8_error = !rune.valid
    end += rune.width
    if rune.valid && line_terminator(rune.code) {
      flags = flags | LINE_CONTINUATION
      produces_value = false
    }
  } else {
    code = match byte {
      b'b' => 8U
      b'f' => 12U
      b'n' => 10U
      b'r' => 13U
      b't' => 9U
      b'v' => 11U
      _ => byte.to_uint()
    }
    end += 1
  }
  { code, end, flags, valid, produces_value, utf8_error, }
}

///|
/// Append a JS code point as one or two UTF-16 units, including lone surrogates.
fn append_literal_code(units : Array[UInt16], code : UInt32) -> Unit {
  if code <= 0xffffU {
    units.push(code.to_uint16())
  } else {
    let astral = code - 0x10000U
    units.push((0xd800U | (astral >> 10)).to_uint16())
    units.push((0xdc00U | (astral & 1023U)).to_uint16())
  }
}
