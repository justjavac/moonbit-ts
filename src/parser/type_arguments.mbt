///|
/// Match a type-list close without treating expression shifts as type punctuation.
fn is_type_close(kind : @lexer.TokenKind) -> Bool {
  kind
  is (GreaterThan
  | GreaterThanEquals
  | ShiftRight
  | ShiftUnsigned
  | ShiftRightEquals
  | ShiftUnsignedEquals)
}

///|
/// Admit `Outer<<T>(x: T) => T>` without reclassifying expression shifts.
fn Context::type_arguments_start(self : Context) -> Bool raise ParseStop {
  if self.current.newline_before() {
    return false
  }
  if self.current.kind == LessThan {
    return !(self.lang == Tsx && self.jsx_close_prefix())
  }
  if self.current.kind == ShiftLeft &&
    self.scanner.rescan_type_open(self.current) is Some(open) {
    self.speculative_bytes()
    self.current = open
    return true
  }
  false
}

///|
/// Consume one closing byte and leave any suffix to the next lexical goal.
fn Context::type_close(
  self : Context,
  anchor : Int32,
  goal~ : @lexer.LexicalGoal = Div,
) -> (Int32, UInt32) raise {
  let token = self.current
  if token.kind != GreaterThan &&
    self.scanner.rescan_type_close(token) is Some(close) {
    self.speculative_bytes()
    self.current = close
  }
  let end = self.current.span.end
  if self.expect(GreaterThan, "'>'", goal~) {
    (end, 0U)
  } else {
    (anchor, @ast.RECOVERED)
  }
}

///|
/// Parse an explicit argument list with bounded nesting and one shared slice.
fn Context::type_arguments(
  self : Context,
  goal~ : @lexer.LexicalGoal = Div,
) -> (@ast.IndexRange, Int32, UInt32) raise {
  let (arguments, end, flags) = self.type_argument_items()
  let (close, close_flags) = self.type_close(end, goal~)
  (arguments, close, flags | close_flags)
}

///|
/// Collect type arguments while leaving the closing token for the caller.
fn Context::type_argument_items(
  self : Context,
) -> (@ast.IndexRange, Int32, UInt32) raise {
  let base = self.scratch.length()
  let mut end = self.current.span.end
  let mut flags = 0U
  self.advance()
  while !is_type_close(self.current.kind) {
    let (argument, argument_end) = self.type_annotation(end)
    self.scratch_push(self.scratch, argument)
    flags = flags | (self.builder.flags(argument) & @ast.RECOVERED)
    end = argument_end
    if self.current.kind != Comma {
      break
    }
    end = self.current.span.end
    self.advance()
  }
  (self.list(base), end, flags)
}
