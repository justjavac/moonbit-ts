///|
/// ASCII fast-run predicates; non-ASCII bytes always return to the caller.
#derive(Debug, Eq)
pub(all) enum Class {
  IdentifierContinue
  HorizontalWhitespace
  DoubleQuotedString
  LineComment
}

///|
/// Scalar source-of-truth classifier, excluding Unicode and lexical escapes.
#inline
pub fn accepts(class : Class, byte : Byte) -> Bool {
  match class {
    IdentifierContinue =>
      (byte >= b'a' && byte <= b'z') ||
      (byte >= b'A' && byte <= b'Z') ||
      (byte >= b'0' && byte <= b'9') ||
      byte == b'_' ||
      byte == b'$'
    HorizontalWhitespace =>
      byte == b' ' || byte == b'\t' || byte == b'\x0b' || byte == b'\x0c'
    DoubleQuotedString =>
      byte >= b' ' && byte < b'\x80' && byte != b'"' && byte != b'\\'
    LineComment => byte < b'\x80' && byte != b'\r' && byte != b'\n'
  }
}

///|
/// Return one bit per accepted lane, using the installed v128 intrinsics.
#inline
#warnings("-alert_experimental")
pub fn mask(class : Class, vector : V128) -> Int32 {
  let valid = match class {
    IdentifierContinue => {
      let lower = @simd.v128_or_(vector, @simd.i8x16_splat(b' '))
      let letters = @simd.v128_and_(
        @simd.i8x16_ge_u(lower, @simd.i8x16_splat(b'a')),
        @simd.i8x16_le_u(lower, @simd.i8x16_splat(b'z')),
      )
      let digits = @simd.v128_and_(
        @simd.i8x16_ge_u(vector, @simd.i8x16_splat(b'0')),
        @simd.i8x16_le_u(vector, @simd.i8x16_splat(b'9')),
      )
      let special = @simd.v128_or_(
        @simd.i8x16_eq(vector, @simd.i8x16_splat(b'_')),
        @simd.i8x16_eq(vector, @simd.i8x16_splat(b'$')),
      )
      @simd.v128_or_(@simd.v128_or_(letters, digits), special)
    }
    HorizontalWhitespace =>
      @simd.v128_or_(
        @simd.v128_or_(
          @simd.i8x16_eq(vector, @simd.i8x16_splat(b' ')),
          @simd.i8x16_eq(vector, @simd.i8x16_splat(b'\t')),
        ),
        @simd.v128_or_(
          @simd.i8x16_eq(vector, @simd.i8x16_splat(b'\x0b')),
          @simd.i8x16_eq(vector, @simd.i8x16_splat(b'\x0c')),
        ),
      )
    DoubleQuotedString => {
      let printable = @simd.v128_and_(
        @simd.i8x16_ge_u(vector, @simd.i8x16_splat(b' ')),
        @simd.i8x16_lt_u(vector, @simd.i8x16_splat(b'\x80')),
      )
      let special = @simd.v128_or_(
        @simd.i8x16_eq(vector, @simd.i8x16_splat(b'"')),
        @simd.i8x16_eq(vector, @simd.i8x16_splat(b'\\')),
      )
      @simd.v128_and_(printable, @simd.v128_not(special))
    }
    LineComment => {
      let ascii = @simd.i8x16_lt_u(vector, @simd.i8x16_splat(b'\x80'))
      let newline = @simd.v128_or_(
        @simd.i8x16_eq(vector, @simd.i8x16_splat(b'\r')),
        @simd.i8x16_eq(vector, @simd.i8x16_splat(b'\n')),
      )
      @simd.v128_and_(ascii, @simd.v128_not(newline))
    }
  }
  @simd.i8x16_bitmask(valid)
}

///|
/// Scan the immutable source view with the scalar predicate.
pub fn scalar_bytes(
  class : Class,
  bytes : BytesView,
  start : Int32,
  end : Int32,
) -> Int32? {
  if start < 0 || end < start || end > bytes.length() {
    return None
  }
  for cursor = start; cursor < end && accepts(class, bytes[cursor]); {
    continue cursor + 1
  } nobreak {
    Some(cursor)
  }
}

///|
/// Scan the prepared fixed buffer with the same scalar predicate.
pub fn scalar_fixed(
  class : Class,
  bytes : FixedArray[Byte],
  start : Int32,
  end : Int32,
) -> Int32? {
  if start < 0 || end < start || end > bytes.length() {
    return None
  }
  for cursor = start; cursor < end && accepts(class, bytes[cursor]); {
    continue cursor + 1
  } nobreak {
    Some(cursor)
  }
}

///|
/// SIMD scans only complete 16-byte blocks and handles the final tail scalarly.
///
/// The caller retains the fixed buffer. This function performs no conversion
/// from BytesView and stops before every non-ASCII byte or lexical special.
#warnings("-alert_experimental")
pub fn vector_fixed(
  class : Class,
  bytes : FixedArray[Byte],
  start : Int32,
  end : Int32,
) -> Int32? {
  if start < 0 || end < start || end > bytes.length() {
    return None
  }
  let mut cursor = start
  for ;; {
    if end - cursor < 16 {
      break
    }
    let accepted = mask(class, @simd.v128_load(bytes, cursor))
    let invalid = accepted ^ 0xffff
    if invalid != 0 {
      return Some(cursor + invalid.ctz())
    }
    cursor += 16
  }
  for cursor = cursor; cursor < end && accepts(class, bytes[cursor]); {
    continue cursor + 1
  } nobreak {
    Some(cursor)
  }
}
