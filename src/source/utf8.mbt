///|
/// One bounded decoding result relative to an owning source view.
///
/// Valid results contain one Unicode scalar and its original byte width. A bad
/// sequence returns U+FFFD, width=1 and valid=false so recovery makes progress.
/// An offset outside [0, length) returns width=0 and valid=false without access.
#valtype
#derive(Debug, Eq)
pub struct Rune {
  code : UInt32
  width : Int32
  valid : Bool
}

///|
/// Count UTF-16 code units for this result, including one per bad recovery byte.
///
/// This describes source position geometry; it does not decode JS escapes or
/// change raw bytes. Out-of-range/EOF results have width and UTF-16 length zero.
pub fn Rune::utf16_width(self : Rune) -> Int32 {
  if self.width == 0 {
    0
  } else if self.valid && self.code > 0xffffU {
    2
  } else {
    1
  }
}

///|
/// Failure of explicit whole-view UTF-8 validation, at the first offending byte.
#derive(Debug, Eq)
pub(all) suberror Utf8Error {
  InvalidSequence(Int32)
}

///|
/// Decode one source scalar without copying or allocating text.
///
/// Rejects overlong encodings, isolated continuations, surrogates, values above
/// U+10FFFF and truncated prefixes. Offsets are relative to the supplied view;
/// negative and EOF/out-of-range offsets are handled before arithmetic/access.
/// Malformed input consumes exactly one byte, leaving later recovery to callers.
pub fn decode_rune(bytes : BytesView, offset : Int32) -> Rune {
  if offset < 0 || offset >= bytes.length() {
    return { code: 0U, width: 0, valid: false, }
  }
  let invalid : Rune = { code: 0xfffdU, width: 1, valid: false, }
  let remaining = bytes.length() - offset
  // Each load is bounded by the remaining bytes of this view.
  let lead = bytes.unsafe_get(offset).to_int()
  if lead < 0x80 {
    return { code: lead.reinterpret_as_uint(), width: 1, valid: true, }
  }
  if lead < 0xc2 || lead > 0xf4 || remaining < 2 {
    return invalid
  }
  let second = bytes.unsafe_get(offset + 1).to_int()
  if lead < 0xe0 {
    if (second & 0xc0) != 0x80 {
      return invalid
    }
    let code = ((lead & 0x1f) << 6) | (second & 0x3f)
    return { code: code.reinterpret_as_uint(), width: 2, valid: true, }
  }
  if remaining < 3 {
    return invalid
  }
  let third = bytes.unsafe_get(offset + 2).to_int()
  // A continuation byte has bits 10xxxxxx. Combine failures across lanes.
  let continuation_errors = (second ^ 0x80) | (third ^ 0x80)
  let payload = ((second & 0x3f) << 6) | (third & 0x3f)
  if lead < 0xf0 {
    let code = ((lead & 0x0f) << 12) | payload
    if (continuation_errors & 0xc0) != 0 ||
      code < 0x800 ||
      (code - 0xd800).reinterpret_as_uint() < 0x800U {
      return invalid
    }
    return { code: code.reinterpret_as_uint(), width: 3, valid: true, }
  }
  if remaining < 4 {
    return invalid
  }
  let fourth = bytes.unsafe_get(offset + 3).to_int()
  let code = ((lead & 7) << 18) | (payload << 6) | (fourth & 0x3f)
  if ((continuation_errors | (fourth ^ 0x80)) & 0xc0) != 0 ||
    code < 0x10000 ||
    code > 0x10ffff {
    return invalid
  }
  { code: code.reinterpret_as_uint(), width: 4, valid: true, }
}

///|
/// Validate every byte in a view; success performs no decoded-text allocation.
///
/// ASCII is checked directly and other scalars use decode_rune. The first bad
/// byte raises InvalidSequence. This optional pass is separate from the lexer,
/// whose normal entry validates the regions it consumes, including skipped text.
#warnings("-alert_experimental")
pub fn validate_utf8(bytes : BytesView) -> Unit raise Utf8Error {
  let length = bytes.length()
  for cursor = 0; cursor < length; {
    let offset = if bytes[cursor] < b'\x80' {
      if length - cursor < 8 {
        continue cursor + 1
      }
      let high = bytes.unsafe_extract_uint64_le_aligned(cursor) &
        0x8080808080808080UL
      if high == 0UL {
        continue cursor + 8
      }
      cursor + high.ctz() / 8
    } else {
      cursor
    }
    let rune = decode_rune(bytes, offset)
    if !rune.valid {
      raise InvalidSequence(offset)
    }
    continue offset + rune.width
  }
}

///|
/// Explicitly validate this immutable source snapshot; no normalized copy is made.
pub fn SourceText::validate_utf8(self : SourceText) -> Unit raise Utf8Error {
  validate_utf8(self.bytes)
}
