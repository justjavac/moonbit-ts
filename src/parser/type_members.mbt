///|
fn Context::object_type(self : Context) -> (@ast.NodeId, Int32) raise {
  let open = self.current.span
  self.advance()
  if self.mapped_type_start() {
    return self.mapped_type(open)
  }
  let (entries, end, flags) = self.type_members(open.end)
  (self.builder.type_literal(entries, { start: open.start, end, }, flags~), end)
}

///|
/// Read a type member tail and its closing brace for object and mapped types.
fn Context::type_members(
  self : Context,
  end : Int32,
) -> (@ast.IndexRange, Int32, UInt32) raise {
  let mut end = end
  let base = self.scratch.length()
  let mut flags = 0U
  while (
          object_key_start(self.current.kind) ||
          self.current.kind is (LeftParen | LessThan)
        ) &&
        !self.type_member_boundary() {
    let (entry, entry_end) = self.type_member()
    end = entry_end
    flags = flags | (self.builder.flags(entry) & @ast.RECOVERED)
    self.scratch_push(self.scratch, entry)
  }
  let close = self.current
  if self.expect(RightBrace, "'}'") {
    end = close.span.end
  } else {
    flags = flags | @ast.RECOVERED
  }
  (self.list(base), end, flags)
}

///|
/// Leave a line-start declaration to the caller after a missing object close.
fn Context::type_member_boundary(self : Context) -> Bool raise ParseStop {
  if !self.current.newline_before() ||
    !(self.current.kind
    is (KwConst | KwLet | KwVar | KwFunction | KwClass | KwImport | KwExport)) {
    return false
  }
  let next = self.lookahead()
  next.kind.is_identifier_name() && !next.newline_before()
}

///|
fn Context::type_member(self : Context) -> (@ast.NodeId, Int32) raise {
  let first = self.current
  let start = first.span.start
  if first.kind is (LeftParen | LessThan) {
    return self.type_signature(CallSignature, None, start, start, 0U)
  }
  if first.kind == KwNew && self.lookahead().kind is (LeftParen | LessThan) {
    self.advance()
    return self.type_signature(
      ConstructSignature,
      None,
      start,
      first.span.end,
      0U,
    )
  }
  let mut flags = 0U
  let mut anchor = start
  if first.kind == KwReadonly {
    let next = self.lookahead()
    if object_key_start(next.kind) && !next.newline_before() {
      flags = @ast.TYPE_MEMBER_READONLY
      anchor = first.span.end
      self.advance()
    }
  }
  if self.current.kind == LeftBracket && self.type_index_start() {
    return self.type_signature(IndexSignature, None, start, anchor, flags)
  }
  let accessor : @ast.NodeKind? = if flags == 0U &&
    self.current.kind is (KwGet | KwSet) &&
    object_key_start(self.lookahead().kind) {
    let kind = if self.current.kind == KwGet {
      Some(@ast.NodeKind::GetSignature)
    } else {
      Some(@ast.NodeKind::SetSignature)
    }
    self.advance()
    kind
  } else {
    None
  }
  let token = self.current
  let (key, end) = if token.kind == LeftBracket {
    flags = flags | @ast.TYPE_MEMBER_COMPUTED
    self.advance()
    let expression = self.expression(2)
    let close = self.current
    if self.expect(RightBracket, "']'") {
      (expression.id, close.span.end)
    } else {
      flags = flags | @ast.RECOVERED
      (expression.id, expression.end)
    }
  } else if token.kind is (StringLiteral | NumericLiteral | BigIntLiteral) {
    let id = self.literal(token)
    self.advance()
    (id, token.span.end)
  } else {
    let key = self.property_name()
    (key.id, key.end)
  }
  flags = flags | (self.builder.flags(key) & @ast.RECOVERED)
  let mut end = end
  if accessor is Some(kind) {
    return self.type_signature(kind, Some(key), start, end, flags)
  }
  if self.current.kind == QuestionMark {
    flags = flags | @ast.TYPE_MEMBER_OPTIONAL
    end = self.current.span.end
    self.advance()
  }
  if self.current.kind is (LeftParen | LessThan) {
    return self.type_signature(MethodSignature, Some(key), start, end, flags)
  }
  let annotation = self.optional_type_annotation()
  if annotation is Some(annotation) {
    end = self.builder.span(annotation).end
    flags = flags | (self.builder.flags(annotation) & @ast.RECOVERED)
  }
  let initializer = if self.current.kind == Equals {
    self.advance()
    let value = self.expression(2)
    end = value.end
    flags = flags | (self.builder.flags(value.id) & @ast.RECOVERED)
    Some(value.id)
  } else {
    None
  }
  end = self.type_member_end(end)
  (
    self.builder.property_signature(
      key,
      annotation,
      initializer,
      { start, end, },
      flags~,
    ),
    end,
  )
}

///|
fn Context::type_index_start(self : Context) -> Bool raise {
  let first = self.lookahead().kind
  first is (RightBracket | Ellipsis) ||
  (
    first.is_identifier_name() &&
    self.second_lookahead().kind is (Colon | Comma)
  )
}

///|
fn Context::type_member_end(
  self : Context,
  end : Int32,
) -> Int32 raise ParseStop {
  if self.current.kind == Comma {
    let end = self.current.span.end
    self.advance()
    end
  } else {
    self.semicolon(end)
  }
}
