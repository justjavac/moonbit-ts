///|
/// Distinguish contextual prefixes from ordinary static/async/get/set names.
fn Context::class_member(
  self : Context,
  derived~ : Bool,
  ambient~ : Bool = false,
  abstract_class~ : Bool = false,
) -> @ast.NodeId raise {
  let token = self.current
  let diagnostic_base = self.diagnostics.length()
  let mut is_static = false
  let mut modifiers = 0U
  let mut is_async = false
  let mut is_generator = false
  let mut kind : @ast.MethodKind = Method
  if self.lang.is_typescript() {
    let (prefixes, static_block) = self.class_modifiers()
    if static_block {
      return self.class_static_block()
    }
    modifiers = prefixes & @ast.CLASS_MODIFIERS
    is_static = (prefixes & @ast.CLASS_STATIC) != 0U
  } else if token.kind == KwStatic && (token.flags & @lexer.HAS_ESCAPE) == 0U {
    self.charge(1)
    let next = self.lookahead()
    if next.kind == LeftBrace {
      return self.class_static_block()
    }
    if class_key_start(next.kind) || next.kind == Star {
      is_static = true
      self.advance()
    }
  }
  if self.current.kind == KwAsync &&
    (self.current.flags & @lexer.HAS_ESCAPE) == 0U {
    self.charge(1)
    let next = self.lookahead()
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
    if class_key_start(self.lookahead().kind) {
      kind = if prefix.kind == KwGet { Get } else { Set }
      self.advance()
    }
  }
  let key_token = self.current
  if key_token.kind == KwAccessor && (key_token.flags & @lexer.HAS_ESCAPE) == 0U {
    self.charge(1)
    let next = self.lookahead()
    if !next.newline_before() && class_key_start(next.kind) {
      return self.unsupported_class_member(token)
    }
  }
  if !class_key_start(key_token.kind) {
    return self.unsupported_class_member(token)
  }
  if self.lang.is_typescript() &&
    key_token.kind == LeftBracket &&
    self.type_index_start() {
    if is_static || (modifiers & (0xffffU ^ @ast.CLASS_READONLY)) != 0U {
      self.error(InvalidClassField, token.span)
    }
    let flags = if (modifiers & @ast.CLASS_READONLY) != 0U {
      @ast.TYPE_MEMBER_READONLY
    } else {
      0U
    }
    return self.type_signature(
        IndexSignature,
        None,
        token.span.start,
        key_token.span.start,
        flags,
      ).0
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
  if self.lang.is_typescript() &&
    self.current.kind == QuestionMark &&
    self.lookahead().kind is (LeftParen | LessThan) {
    modifiers = modifiers | @ast.CLASS_OPTIONAL
    self.advance()
  }
  if self.current.kind == LeftParen ||
    (self.lang.is_typescript() && self.current.kind == LessThan) {
    if (modifiers & (@ast.CLASS_READONLY | @ast.CLASS_DECLARE)) != 0U ||
      (
        (modifiers & @ast.CLASS_ABSTRACT) != 0U &&
        (!abstract_class || is_static)
      ) {
      self.error(InvalidClassMethod, token.span)
    }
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
      typed=self.lang.is_typescript(),
      allow_signature=self.lang.is_typescript(),
      parameter_properties=self.lang.is_typescript() && kind == Constructor,
      type_only=ambient || (modifiers & @ast.CLASS_ABSTRACT) != 0U,
    )
    let span : @source.Span = { start: token.span.start, end: value.end, }
    let flags = if self.diagnostics.length() > diagnostic_base {
      @ast.RECOVERED
    } else {
      0U
    }
    if modifiers != 0U || self.builder.kind(value.id) == FunctionSignature {
      return self.builder.typed_method_definition(
        key.id,
        value.id,
        span,
        kind~,
        computed~,
        is_static~,
        flags=flags | modifiers,
      )
    }
    return self.builder.method_definition(
      key.id,
      value.id,
      span,
      kind~,
      computed~,
      is_static~,
      flags~,
    )
  }
  if is_async || is_generator || kind != Method {
    ignore(self.expect(LeftParen, "'(' to start method parameters"))
    return self.recover_class_member(token, initial_end=Some(end))
  }
  if (modifiers & @ast.CLASS_ABSTRACT) != 0U && (!abstract_class || is_static) {
    self.error(InvalidClassField, token.span)
  }
  if key_token.kind == PrivateIdentifier &&
    (
      modifiers &
      (@ast.CLASS_ACCESSIBILITY | @ast.CLASS_DECLARE | @ast.CLASS_ABSTRACT)
    ) !=
    0U {
    self.error(InvalidClassField, key_token.span)
  }
  self.finish_class_field(
    token,
    key_token,
    key,
    end,
    computed~,
    is_static~,
    diagnostic_base~,
    modifiers~,
  )
}

///|
fn Context::parameter_property_modifiers(self : Context) -> UInt32 raise {
  let mut flags = 0U
  for ;; {
    let token = self.current
    let flag = match token.kind {
      KwPublic => @ast.CLASS_PUBLIC
      KwProtected => @ast.CLASS_PROTECTED
      KwPrivate => @ast.CLASS_PRIVATE
      KwReadonly => @ast.CLASS_READONLY
      KwOverride => @ast.CLASS_OVERRIDE
      _ => break
    }
    if (token.flags & @lexer.HAS_ESCAPE) != 0U {
      break
    }
    self.charge(1)
    let next = self.lookahead()
    if next.newline_before() ||
      !(next.kind.is_identifier_name() ||
      next.kind is (LeftBrace | LeftBracket | Ellipsis)) {
      break
    }
    if (flag & flags) != 0U ||
      (
        (flags & @ast.CLASS_ACCESSIBILITY) != 0U &&
        (flag & @ast.CLASS_ACCESSIBILITY) != 0U
      ) {
      self.error(InvalidConstructor, token.span)
    }
    flags = flags | flag
    self.advance()
  }
  flags
}

///|
fn Context::parameter_property_binding(
  self : Context,
  id : @ast.NodeId,
) -> Bool raise @ast.AstError {
  match self.builder.data(id) {
    Identifier(_) => true
    TypedParameter(binding, _, _) =>
      self.builder.kind(binding) == Identifier &&
      (self.builder.flags(id) & @ast.THIS_PARAMETER) == 0U
    AssignmentPattern(binding, _) => self.builder.kind(binding) == Identifier
    _ => false
  }
}

///|
fn Context::class_modifiers(self : Context) -> (UInt32, Bool) raise {
  let mut flags = 0U
  for ;; {
    let token = self.current
    if (token.flags & @lexer.HAS_ESCAPE) != 0U {
      break
    }
    let flag = match token.kind {
      KwStatic => @ast.CLASS_STATIC
      KwPublic => @ast.CLASS_PUBLIC
      KwProtected => @ast.CLASS_PROTECTED
      KwPrivate => @ast.CLASS_PRIVATE
      KwReadonly => @ast.CLASS_READONLY
      KwOverride => @ast.CLASS_OVERRIDE
      KwDeclare => @ast.CLASS_DECLARE
      KwAbstract => @ast.CLASS_ABSTRACT
      _ => break
    }
    self.charge(1)
    let next = self.lookahead()
    if flag == @ast.CLASS_STATIC && next.kind == LeftBrace && flags == 0U {
      return (flags, true)
    }
    if (!class_key_start(next.kind) && next.kind != Star) ||
      (flag != @ast.CLASS_STATIC && next.newline_before()) {
      break
    }
    if (flag & flags) != 0U ||
      (
        (flag & @ast.CLASS_ACCESSIBILITY) != 0U &&
        (flags & @ast.CLASS_ACCESSIBILITY) != 0U
      ) {
      self.error(InvalidClassField, token.span)
    }
    flags = flags | flag
    self.advance()
  }
  (flags, false)
}
