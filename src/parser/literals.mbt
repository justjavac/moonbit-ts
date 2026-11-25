///|
/// Translate numeric lexical facts into the AST flag namespace.
fn number_flags(token : @lexer.Token) -> UInt32 {
  let octal = if (token.flags & @lexer.LEGACY_OCTAL) != 0U {
    @ast.LEGACY_OCTAL_NUMBER
  } else {
    0U
  }
  let decimal = if (token.flags & @lexer.LEGACY_NON_OCTAL_DECIMAL) != 0U {
    @ast.LEGACY_NON_OCTAL_NUMBER
  } else {
    0U
  }
  octal | decimal
}

///|
/// Keep legacy string obligations even when token collection is disabled.
fn string_flags(token : @lexer.Token) -> UInt32 {
  let octal = if (token.flags & @lexer.LEGACY_OCTAL_ESCAPE) != 0U {
    @ast.LEGACY_OCTAL_STRING_ESCAPE
  } else {
    0U
  }
  let decimal = if (token.flags & @lexer.LEGACY_NON_OCTAL_ESCAPE) != 0U {
    @ast.LEGACY_NON_OCTAL_STRING_ESCAPE
  } else {
    0U
  }
  octal | decimal
}

///|
/// Reinterpret only the scanner's most recent consumed slash at a primary site.
fn Context::primary_token(self : Context) -> @lexer.Token raise ParseStop {
  if self.current.kind is (Slash | SlashEquals) {
    // The source-byte budget already covers the scanner's forward pass. Only
    // the one/two slash bytes are scanned twice by this reinterpretation.
    self.charge(self.current.span.end - self.current.span.start)
    if self.scanner.rescan_regexp(self.current) is Some(token) {
      self.current = token
    }
  }
  self.current
}

///|
/// Build one raw literal without decoding strings or converting numeric values.
fn Context::literal(self : Context, token : @lexer.Token) -> @ast.NodeId raise {
  match token.kind {
    NumericLiteral => {
      let flags = number_flags(token)
      if self.strict && flags != 0U {
        self.error(InvalidNumber, token.span)
      }
      self.builder.number(token.span, flags~)
    }
    BigIntLiteral => self.builder.bigint_literal(token.span)
    StringLiteral => {
      let flags = string_flags(token)
      if self.strict && flags != 0U {
        self.error(InvalidStringEscape, token.span)
      }
      self.builder.string_literal(token.span, flags~)
    }
    KwTrue => self.builder.boolean_literal(true, token.span)
    KwFalse => self.builder.boolean_literal(false, token.span)
    KwNull => self.builder.null_literal(token.span)
    KwThis => self.builder.this_expression(token.span)
    RegExpLiteral => self.regexp_literal(token)
    _ => raise @ast.AstError::InvalidPayload
  }
}
