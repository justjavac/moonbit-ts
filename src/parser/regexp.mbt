///|
/// Validate a complete source-backed pattern using the caller's remaining budget.
fn Context::regexp_literal(
  self : Context,
  token : @lexer.Token,
) -> @ast.NodeId raise {
  let source = self.scanner.source()
  let bytes = source.bytes()
  let mut end = token.span.end
  let mut mask = 0U
  let mut count = 0
  for ;; {
    if end <= token.span.start + 1 || count > 8 {
      raise @ast.AstError::InvalidPayload
    }
    self.charge(1)
    let byte = bytes[end - 1]
    if byte == b'/' {
      break
    }
    let bit = @lexer.regexp_flag(byte)
    if bit == 0U || (mask & bit) != 0U {
      raise @ast.AstError::InvalidPayload
    }
    mask = mask | bit
    end -= 1
    count += 1
  }
  let pattern : @source.Span = { start: token.span.start + 1, end: end - 1, }
  let remaining = self.max_steps - self.steps
  self.reserve_scratch(0)
  let validation = @regexp.validate(
    @regexp.RegExpInput(source, pattern, flags=mask),
    max_work=remaining,
    max_depth=self.max_depth - self.depth,
    max_captures=remaining,
    max_scratch=self.max_scratch - self.scratch_size(),
  )
  self.charge(validation.work())
  let flags = match validation.status() {
    Valid => 0U
    Invalid => {
      let issue = validation.diagnostics()[0]
      if issue.code == @regexp.RegExpCode::InvalidUtf8 {
        self.error(InvalidUtf8, issue.span)
      } else {
        self.diagnostics.push(
          @diagnostics.Diagnostic(InvalidRegExpPattern, issue.span, parameters=[
            Number(issue.code.id().reinterpret_as_int()),
          ]),
        )
      }
      @ast.RECOVERED
    }
    Limited => raise ParseStop::RegExpLimit(validation.diagnostics()[0])
  }
  self.builder.regexp_literal(pattern, mask, token.span, flags~)
}
