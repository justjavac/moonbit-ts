///|
/// Compound punctuators whose first byte can close a TypeScript type list.
fn TokenKind::can_split_type_close(self : TokenKind) -> Bool {
  self
  is (GreaterThanEquals
  | ShiftRight
  | ShiftUnsigned
  | ShiftRightEquals
  | ShiftUnsignedEquals)
}

///|
/// Shorten the latest consumed compound right-angle token to a single `>`.
///
/// The remainder is scanned by the next call under its ordinary lexical goal.
/// A retained token is replaced in place. Use checkpoint_current to restore
/// its original extent and table entry.
pub fn Scanner::rescan_type_close(self : Scanner, token : Token) -> Token? {
  if !token.kind.can_split_type_close() {
    return None
  }
  self.split_type_angle(token, GreaterThan)
}

///|
/// Split a type argument list immediately followed by a generic signature.
pub fn Scanner::rescan_type_open(self : Scanner, token : Token) -> Token? {
  if token.kind != ShiftLeft {
    return None
  }
  self.split_type_angle(token, LessThan)
}

///|
fn Scanner::split_type_angle(
  self : Scanner,
  token : Token,
  kind : TokenKind,
) -> Token? {
  if self.has_peek ||
    self.last_goal != Div ||
    token != self.peek_token ||
    self.cursor != token.span.end {
    return None
  }
  let start = token.span.start
  self.invalidate_checkpoints(start)
  let close : Token = {
    kind,
    flags: token.flags,
    span: { start, end: start + 1, },
  }
  self.cursor = close.span.end
  self.peek_token = close
  if self.collect_tokens {
    self.tokens[self.last_tokens] = close
  }
  self.count_scanned(1)
  Some(close)
}
