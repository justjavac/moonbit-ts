///|
/// Distinguish contextual prefixes from ordinary static/async/get/set names.
fn Context::class_member(self : Context, derived~ : Bool) -> @ast.NodeId raise {
  let token = self.current
  let diagnostic_base = self.diagnostics.length()
  let mut is_static = false
  let mut is_async = false
  let mut is_generator = false
  let mut kind : @ast.MethodKind = Method
  if token.kind == KwStatic && (token.flags & @lexer.HAS_ESCAPE) == 0U {
    self.charge(1)
    let next = self.scanner.peek()
    if next.kind == LeftBrace {
      return self.unsupported_class_member(token)
    }
    if class_key_start(next.kind) || next.kind == Star {
      is_static = true
      self.advance()
    }
  }
  if self.current.kind == KwAsync &&
    (self.current.flags & @lexer.HAS_ESCAPE) == 0U {
    self.charge(1)
    let next = self.scanner.peek()
    if !next.newline_before() &&
      (class_key_start(next.kind) || next.kind == Star) {
      is_async = true
      self.advance()
    }
  }
  if self.current.kind == Star {
    is_generator = true
    self.advance()
  }
  if !is_async &&
    !is_generator &&
    self.current.kind is (KwGet | KwSet) &&
    (self.current.flags & @lexer.HAS_ESCAPE) == 0U {
    self.charge(1)
    let prefix = self.current
    if class_key_start(self.scanner.peek().kind) {
      kind = if prefix.kind == KwGet { Get } else { Set }
      self.advance()
    }
  }
  let key_token = self.current
  if key_token.kind == KwAccessor && (key_token.flags & @lexer.HAS_ESCAPE) == 0U {
    self.charge(1)
    let next = self.scanner.peek()
    if !next.newline_before() && class_key_start(next.kind) {
      return self.unsupported_class_member(token)
    }
  }
  if !class_key_start(key_token.kind) {
    return self.unsupported_class_member(token)
  }
  let computed = key_token.kind == LeftBracket
  let mut end = key_token.span.end
  let key : Parsed = if computed {
    self.advance()
    let key = self.expression(2, allow_in=true)
    end = key.end
    if self.current.kind == RightBracket {
      end = self.current.span.end
      self.advance()
    } else {
      ignore(self.expect(RightBracket, "']'"))
    }
    key
  } else if key_token.kind is (StringLiteral | NumericLiteral | BigIntLiteral) {
    let id = self.literal(key_token)
    self.advance()
    { id, start: key_token.span.start, end: key_token.span.end, facts: 0U, }
  } else {
    self.property_name()
  }
  if self.current.kind == LeftParen {
    if !computed {
      let name = self.class_field_name(key_token)
      let private = key_token.kind == PrivateIdentifier
      if (name == 1 && private) || (name == 2 && is_static && !private) {
        self.error(InvalidClassMethod, key_token.span)
      }
      if name == 1 && !private && !is_static {
        if kind is (Get | Set) || is_async || is_generator {
          self.error(InvalidConstructor, key_token.span)
        }
        if kind == Method {
          kind = Constructor
        }
      }
    }
    let accessor : @ast.PropertyKind = match kind {
      Get => Get
      Set => Set
      _ => Init
    }
    let value = self.method_function(
      accessor,
      is_async,
      is_generator,
      super_call=derived && kind == Constructor,
    )
    return self.builder.method_definition(
      key.id,
      value.id,
      { start: token.span.start, end: value.end, },
      kind~,
      computed~,
      is_static~,
      flags=if self.diagnostics.length() > diagnostic_base {
        @ast.RECOVERED
      } else {
        0U
      },
    )
  }
  if is_async || is_generator || kind != Method {
    ignore(self.expect(LeftParen, "'(' to start method parameters"))
    return self.recover_class_member(token, initial_end=Some(end))
  }
  self.finish_class_field(
    token,
    key_token,
    key,
    end,
    computed~,
    is_static~,
    diagnostic_base~,
  )
}
