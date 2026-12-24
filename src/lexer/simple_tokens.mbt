///|
const ASCII_HIGH_BITS : UInt64 = 0x8080808080808080UL

///|
/// Return the high bit in each byte that is not an ASCII identifier continuation.
#inline
fn identifier_stops(word : UInt64) -> UInt64 {
  // Isolate seven-bit lanes so none of the additions can carry into a neighbor.
  let lane_mask = 0x7f7f7f7f7f7f7f7fUL
  let ascii = word & lane_mask
  let lower = ascii | 0x2020202020202020UL
  // Addition crosses bit 7 at the lower bound and again just past the upper bound.
  let letters = (lower + 0x1f1f1f1f1f1f1f1fUL) &
    ((lower + 0x0505050505050505UL) ^ ASCII_HIGH_BITS)
  let digits = (ascii + 0x5050505050505050UL) &
    ((ascii + 0x4646464646464646UL) ^ ASCII_HIGH_BITS)
  let underscore = ((ascii ^ 0x5f5f5f5f5f5f5f5fUL) + lane_mask) ^
    ASCII_HIGH_BITS
  let dollar = ((ascii ^ 0x2424242424242424UL) + lane_mask) ^ ASCII_HIGH_BITS
  let rejected = (letters | digits | underscore | dollar) ^ ASCII_HIGH_BITS
  (rejected | word) & ASCII_HIGH_BITS
}

///|
/// Scan short names as bytes and load full words directly from the source view.
#warnings("-alert_experimental")
fn simple_identifier_end(bytes : BytesView, start : Int32) -> Int32 {
  let length = bytes.length()
  let prefix = start + Int32::min(3, length - start)
  for cursor in (start + 1)..<prefix {
    if !identifier_byte(bytes.unsafe_get(cursor)) {
      return cursor
    }
  }
  let mut cursor = prefix
  while length - cursor >= 8 {
    let stops = identifier_stops(bytes.unsafe_extract_uint64_le_aligned(cursor))
    if stops != 0UL {
      return cursor + stops.ctz() / 8
    }
    cursor += 8
  }
  while cursor < length && identifier_byte(bytes.unsafe_get(cursor)) {
    cursor += 1
  }
  cursor
}

///|
/// Commit a common Div token without the general trivia and lexical dispatch.
/// A miss keeps the cursor and all rescan frontiers intact.
fn Scanner::try_simple_token(self : Scanner) -> Bool {
  let bytes = self.bytes
  let length = bytes.length()
  let mut start = self.cursor
  if start == length {
    return false
  }
  let mut flags = 0U
  match bytes.unsafe_get(start) {
    b'\n' => {
      start += 1
      flags = NEWLINE_BEFORE
      // Large whitespace regions belong to the full trivia scanner.
      let indent_end = start + Int32::min(length - start, 32)
      while start < indent_end && bytes.unsafe_get(start) == b' ' {
        start += 1
      }
    }
    b' ' => start += 1
    _ => ()
  }
  if start == length {
    return false
  }
  let byte = bytes.unsafe_get(start)
  let mut end = start + 1
  let kind : TokenKind = match byte {
    b'a'..<=b'z' | b'A'..<=b'Z' | b'_' | b'$' => {
      end = simple_identifier_end(bytes, start)
      if end < length {
        let next = bytes.unsafe_get(end)
        if next >= b'\x80' || next == b'\\' {
          return false
        }
      }
      if byte is (b'a'..<=b'z') {
        keyword(bytes[start:end]).unwrap_or(Identifier)
      } else {
        Identifier
      }
    }
    b'(' => LeftParen
    b')' => RightParen
    b'{' => LeftBrace
    b'}' => RightBrace
    b'[' => LeftBracket
    b']' => RightBracket
    b';' => Semicolon
    b',' => Comma
    b':' => Colon
    b'~' => BitNot
    b'<' if self.html_comments => return false
    b'>'
    | b'<'
    | b'='
    | b'!'
    | b'?'
    | b'+'
    | b'*'
    | b'&'
    | b'|'
    | b'%'
    | b'^' => {
      let matched = punctuator(bytes, start)
      end = start + matched.length
      matched.kind
    }
    _ => return false
  }
  let diagnostics = self.diagnostics.length()
  self.last_start = self.cursor
  self.last_line_start = self.line_start
  self.last_diagnostics = diagnostics
  self.last_trivia_diagnostics = diagnostics
  self.last_goal = Div
  self.line_start = false
  self.cursor = end
  self.peek_token = { kind, flags, span: { start, end, }, }
  true
}
