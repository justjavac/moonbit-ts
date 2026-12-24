///|
/// Native ASCII bulk policy; scalar remains the default until full-lexer calibration.
///
/// Simd lazily copies this source view into a private FixedArray only after a
/// safe ASCII run covers at least max(512, source.length()/8) bytes. Small runs
/// remain scalar. All non-ASCII bytes and lexical specials return to the normal
/// scanner; this does not skip UTF-8 validation or decode cooked values.
#derive(Debug, Eq)
pub(all) enum BulkPolicy {
  Scalar
  Simd
}

///|
/// Region-specific ASCII predicates, never accepting non-ASCII source bytes.
#derive(Eq)
priv enum AsciiRegion {
  Identifier
  Whitespace
  SingleString
  DoubleString
  LineComment
  BlockComment
  JsxName
  SingleJsxAttribute
  DoubleJsxAttribute
  JsxText
}

///|
/// Scalar oracle and scalar tails use exactly the same safe-region predicate.
#inline
fn ascii_accepts(region : AsciiRegion, byte : Byte) -> Bool {
  if byte >= b'\x80' {
    return false
  }
  match region {
    Identifier => identifier_byte(byte)
    JsxName => identifier_byte(byte) || byte == b'-'
    Whitespace =>
      byte == b' ' || byte == b'\t' || byte == b'\x0b' || byte == b'\x0c'
    SingleString | DoubleString =>
      byte != (if region == SingleString { b'\'' } else { b'"' }) &&
      byte != b'\\' &&
      byte != b'\r' &&
      byte != b'\n'
    LineComment => byte != b'\r' && byte != b'\n'
    BlockComment => byte != b'*' && byte != b'\r' && byte != b'\n'
    SingleJsxAttribute | DoubleJsxAttribute =>
      byte != (if region == SingleJsxAttribute { b'\'' } else { b'"' }) &&
      byte != b'&'
    JsxText =>
      byte != b'<' &&
      byte != b'>' &&
      byte != b'{' &&
      byte != b'}' &&
      byte != b'&'
  }
}

///|
/// Match complete ASCII lanes with the installed experimental native intrinsics.
#inline
#warnings("-alert_experimental")
fn ascii_mask(region : AsciiRegion, vector : V128) -> Int32 {
  let ascii = @simd.i8x16_lt_u(vector, @simd.i8x16_splat(b'\x80'))
  let accepted = match region {
    Identifier | JsxName => {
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
      let names = @simd.v128_or_(@simd.v128_or_(letters, digits), special)
      if region == JsxName {
        @simd.v128_or_(names, @simd.i8x16_eq(vector, @simd.i8x16_splat(b'-')))
      } else {
        names
      }
    }
    Whitespace =>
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
    SingleString | DoubleString | LineComment | BlockComment => {
      let newline = @simd.v128_or_(
        @simd.i8x16_eq(vector, @simd.i8x16_splat(b'\r')),
        @simd.i8x16_eq(vector, @simd.i8x16_splat(b'\n')),
      )
      let special = if region == LineComment {
        newline
      } else if region == BlockComment {
        @simd.v128_or_(newline, @simd.i8x16_eq(vector, @simd.i8x16_splat(b'*')))
      } else {
        let quote = if region == SingleString { b'\'' } else { b'"' }
        @simd.v128_or_(
          newline,
          @simd.v128_or_(
            @simd.i8x16_eq(vector, @simd.i8x16_splat(quote)),
            @simd.i8x16_eq(vector, @simd.i8x16_splat(b'\\')),
          ),
        )
      }
      @simd.v128_and_(ascii, @simd.v128_not(special))
    }
    SingleJsxAttribute | DoubleJsxAttribute => {
      let quote = if region == SingleJsxAttribute { b'\'' } else { b'"' }
      let special = @simd.v128_or_(
        @simd.i8x16_eq(vector, @simd.i8x16_splat(quote)),
        @simd.i8x16_eq(vector, @simd.i8x16_splat(b'&')),
      )
      @simd.v128_and_(ascii, @simd.v128_not(special))
    }
    JsxText => {
      let braces = @simd.v128_or_(
        @simd.i8x16_eq(vector, @simd.i8x16_splat(b'{')),
        @simd.i8x16_eq(vector, @simd.i8x16_splat(b'}')),
      )
      let angles = @simd.v128_or_(
        @simd.i8x16_eq(vector, @simd.i8x16_splat(b'<')),
        @simd.i8x16_eq(vector, @simd.i8x16_splat(b'>')),
      )
      let special = @simd.v128_or_(
        @simd.v128_or_(braces, angles),
        @simd.i8x16_eq(vector, @simd.i8x16_splat(b'&')),
      )
      @simd.v128_and_(ascii, @simd.v128_not(special))
    }
  }
  @simd.i8x16_bitmask(accepted)
}

///|
/// Scan a bounded immutable source run with the scalar oracle.
fn ascii_scalar(
  region : AsciiRegion,
  bytes : BytesView,
  start : Int32,
  end : Int32,
) -> Int32 {
  for cursor = start; cursor < end && ascii_accepts(region, bytes[cursor]); {
    continue cursor + 1
  } nobreak {
    cursor
  }
}

///|
/// The first marked lane is zero; borrow can also mark later lanes.
#inline
fn zero_byte_candidates(word : UInt64) -> UInt64 {
  (word - 0x0101010101010101UL) & word.lnot() & ASCII_HIGH_BITS
}

///|
/// Stop before UTF-8, a line break, or a possible block comment terminator.
#inline(never)
#warnings("-alert_experimental")
fn comment_ascii_end(bytes : BytesView, start : Int32, block~ : Bool) -> Int32 {
  let length = bytes.length()
  let mut cursor = start
  while length - cursor >= 8 {
    let word = bytes.unsafe_extract_uint64_le_aligned(cursor)
    let line_stops = (word & ASCII_HIGH_BITS) |
      zero_byte_candidates(word ^ 0x0a0a0a0a0a0a0a0aUL) |
      zero_byte_candidates(word ^ 0x0d0d0d0d0d0d0d0dUL)
    let stops = if block {
      line_stops | zero_byte_candidates(word ^ 0x2a2a2a2a2a2a2a2aUL)
    } else {
      line_stops
    }
    if stops != 0UL {
      return cursor + stops.ctz() / 8
    }
    cursor += 8
  }
  ascii_scalar(
    if block {
      BlockComment
    } else {
      LineComment
    },
    bytes,
    cursor,
    length,
  )
}

///|
/// Load only complete blocks within the declared view and finish with a scalar tail.
#warnings("-alert_experimental")
fn ascii_vector(
  region : AsciiRegion,
  bytes : FixedArray[Byte],
  start : Int32,
  end : Int32,
) -> Int32 {
  let mut cursor = start
  while end - cursor >= 16 {
    let rejected = ascii_mask(region, @simd.v128_load(bytes, cursor)) ^ 0xffff
    if rejected != 0 {
      return cursor + rejected.ctz()
    }
    cursor += 16
  }
  for cursor = cursor; cursor < end && ascii_accepts(region, bytes[cursor]); {
    continue cursor + 1
  } nobreak {
    cursor
  }
}

///|
/// Lazily prepare only a source-dominant safe run; no lexical state depends on the cache.
fn Scanner::ascii_end(
  self : Scanner,
  region : AsciiRegion,
  start : Int32,
) -> Int32 {
  let end = self.bytes.length()
  if self.bulk_policy == Scalar {
    return ascii_scalar(region, self.bytes, start, end)
  }
  if self.simd_bytes is Some(bytes) {
    return ascii_vector(region, bytes, start, end)
  }
  let probe = Int32::max(512, end / 8)
  let probe_end = start + Int32::min(probe, end - start)
  let prefix = ascii_scalar(region, self.bytes, start, probe_end)
  if prefix != probe_end || end - prefix < 16 {
    return prefix
  }
  let bytes = self.bytes.to_fixedarray()
  self.simd_bytes = Some(bytes)
  ascii_vector(region, bytes, prefix, end)
}

///|
/// Bytes copied for this scanner's private SIMD buffer, zero when not prepared.
///
/// Preparation is source-local, at most once, and never affects tokens or rewind.
/// This observation includes only the extra FixedArray payload, not runtime
/// headers, source ownership, tables, peak RSS or allocator metadata.
pub fn Scanner::simd_prepared_bytes(self : Scanner) -> Int32 {
  match self.simd_bytes {
    None => 0
    Some(bytes) => bytes.length()
  }
}
