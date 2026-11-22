///|
/// Native inline token: kind, flags and one half-open byte span.
#valtype
#derive(Debug, Eq)
pub(all) struct Token {
  kind : TokenKind
  flags : UInt32
  span : @source.Span
}

///|
/// Whether trivia before the token contained a line terminator.
pub fn Token::newline_before(self : Token) -> Bool {
  (self.flags & NEWLINE_BEFORE) != 0U
}

///|
/// Check byte bounds and reserved flag bits against an owning source snapshot.
pub fn Token::is_valid(self : Token, source : @source.SourceText) -> Bool {
  if (self.flags & TOKEN_FLAGS_MASK) != self.flags ||
    !self.span.is_valid() ||
    self.span.end > source.length() {
    return false
  }
  if self.kind == Eof {
    self.span.start == source.length() && self.span.end == self.span.start
  } else {
    self.span.end > self.span.start
  }
}

///|
/// Comment retention policy shared by parse entry points and scanner snapshots.
#derive(Debug, Eq)
pub(all) enum CommentPolicy {
  Collect
  Skip
}

///|
/// Kind of a retained source comment.
#derive(Debug, Eq)
pub(all) enum CommentKind {
  Line
  Block
  Hashbang
}

///|
/// A comment is an inline kind/span value; its text stays in the source.
#valtype
#derive(Debug, Eq)
pub(all) struct Comment {
  kind : CommentKind
  span : @source.Span
}
