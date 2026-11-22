///|
/// Inline entity result; unknown/malformed references preserve the original ampersand.
#valtype
priv struct ScannedEntity {
  code : UInt32
  end : Int32
  valid : Bool
}

///|
/// Decode one semicolon-terminated XHTML or numeric reference without creating text.
fn jsx_entity_at(bytes : BytesView, start : Int32) -> ScannedEntity {
  let miss : ScannedEntity = { code: 0U, end: start + 1, valid: false, }
  let mut end = start + 1
  let mut code = 0U
  if end >= bytes.length() {
    return miss
  }
  if bytes[end] == b'#' {
    end += 1
    let radix = if end < bytes.length() && bytes[end] == b'x' {
      end += 1
      16
    } else {
      10
    }
    let digits = end
    while end < bytes.length() {
      let digit = hex_digit(bytes[end])
      if digit < 0 || digit >= radix {
        break
      }
      code = if code > 0x10ffffU {
        0x110000U
      } else {
        let next = code * radix.reinterpret_as_uint() +
          digit.reinterpret_as_uint()
        if next > 0x10ffffU {
          0x110000U
        } else {
          next
        }
      }
      end += 1
    }
    if end == digits || code > 0x10ffffU {
      return miss
    }
  } else {
    let name = end
    while end < bytes.length() &&
          (
            (bytes[end] >= b'a' && bytes[end] <= b'z') ||
            (bytes[end] >= b'A' && bytes[end] <= b'Z') ||
            (bytes[end] >= b'0' && bytes[end] <= b'9')
          ) {
      end += 1
    }
    match jsx_entity_name(bytes[name:end]) {
      Some(value) => code = value
      None => return miss
    }
  }
  if end >= bytes.length() || bytes[end] != b';' {
    return miss
  }
  { code, end: end + 1, valid: true, }
}

///|
/// Decode entities after source/region validation; whitespace and backslashes stay literal.
fn decode_jsx(content : BytesView) -> CookedText {
  let units : Array[UInt16] = Array(
    capacity=if content.length() <= 64 { content.length() } else { 64 },
  )
  let mut offset = 0
  while offset < content.length() {
    if content[offset] == b'&' {
      let entity = jsx_entity_at(content, offset)
      if entity.valid {
        append_literal_code(units, entity.code)
        offset = entity.end
        continue
      }
    }
    let rune = @source.decode_rune(content, offset)
    append_literal_code(units, rune.code)
    offset += rune.width
  }
  CookedText(units)
}
