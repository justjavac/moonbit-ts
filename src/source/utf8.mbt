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
  let lead = bytes[offset].to_int()
  if lead < 0x80 {
    return { code: lead.reinterpret_as_uint(), width: 1, valid: true, }
  }
  let width = if lead >= 0xc2 && lead <= 0xdf {
    2
  } else if lead >= 0xe0 && lead <= 0xef {
    3
  } else if lead >= 0xf0 && lead <= 0xf4 {
    4
  } else {
    return invalid
  }
  if remaining < width {
    return invalid
  }
  let second = bytes[offset + 1].to_int()
  if second < 0x80 ||
    second > 0xbf ||
    (lead == 0xe0 && second < 0xa0) ||
    (lead == 0xed && second >= 0xa0) ||
    (lead == 0xf0 && second < 0x90) ||
    (lead == 0xf4 && second >= 0x90) {
    return invalid
  }
  let mut code = lead &
    (if width == 2 { 0x1f } else if width == 3 { 0x0f } else { 0x07 })
  for index in 1..<width {
    let byte = bytes[offset + index].to_int()
    if byte < 0x80 || byte > 0xbf {
      return invalid
    }
    code = (code << 6) | (byte & 0x3f)
  }
  { code: code.reinterpret_as_uint(), width, valid: true, }
}

///|
/// Validate every byte in a view; success performs no decoded-text allocation.
///
/// ASCII is checked directly and other scalars use decode_rune. The first bad
/// byte raises InvalidSequence. This optional pass is separate from the lexer,
/// whose normal entry validates the regions it consumes, including skipped text.
pub fn validate_utf8(bytes : BytesView) -> Unit raise Utf8Error {
  for offset = 0; offset < bytes.length(); {
    if bytes[offset] < b'\x80' {
      continue offset + 1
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
