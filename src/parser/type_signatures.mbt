///|
fn Context::type_callable_start(self : Context) -> Bool raise {
  match self.current.kind {
    LessThan | KwNew => true
    KwAbstract => self.lookahead().kind == KwNew
    LeftParen => self.type_paren_signature()
    _ => false
  }
}

///|
/// Decide ordinary parentheses with bounded lexical lookahead. Binding
/// patterns use the parser checkpoint so nested defaults retain their grammar.
fn Context::type_paren_signature(self : Context) -> Bool raise {
  let first = self.lookahead()
  if first.kind is (RightParen | Ellipsis) {
    return true
  }
  if first.kind is (LeftBrace | LeftBracket) {
    let checkpoint = self.checkpoint()
    let matched = {
      errdefer self.rewind(checkpoint)
      let errors = self.diagnostics.length()
      self.advance()
      ignore(self.binding_pattern())
      self.diagnostics.length() == errors &&
      (
        signature_parameter_follower(self.current.kind) ||
        (self.current.kind == RightParen && self.lookahead().kind == Arrow)
      )
    }
    self.rewind(checkpoint)
    return matched
  }
  if !first.kind.is_identifier_name() {
    return false
  }
  self.charge(4)
  let checkpoint = self.scanner.checkpoint() catch {
    @lexer.CheckpointError::LimitExceeded => raise ParseStop::WorkLimit
    error => raise error
  }
  let matched = {
    errdefer self.scanner.rewind(checkpoint)
    ignore(self.next_probe())
    let next = self.next_probe()
    signature_parameter_follower(next.kind) ||
    (next.kind == RightParen && self.lookahead().kind == Arrow)
  }
  self.scanner.rewind(checkpoint)
  matched
}

///|
fn signature_parameter_follower(kind : @lexer.TokenKind) -> Bool {
  kind is (Colon | Comma | QuestionMark | Equals)
}

///|
fn Context::callable_type(self : Context) -> (@ast.NodeId, Int32) raise {
  let start = self.current.span.start
  let mut flags = 0U
  let mut anchor = start
  if self.current.kind == KwAbstract {
    flags = @ast.ABSTRACT_CONSTRUCTOR
    self.advance()
  }
  let kind : @ast.NodeKind = if self.current.kind == KwNew {
    anchor = self.current.span.end
    self.advance()
    ConstructorType
  } else {
    FunctionType
  }
  self.type_signature(kind, None, start, anchor, flags)
}

///|
/// All callable nodes share a signature record and a source-ordered parameter list.
fn Context::type_signature(
  self : Context,
  kind : @ast.NodeKind,
  key : @ast.NodeId?,
  start : Int32,
  anchor : Int32,
  flags : UInt32,
) -> (@ast.NodeId, Int32) raise {
  let errors = self.diagnostics.length()
  let types = if kind is (IndexSignature | GetSignature | SetSignature) {
    @ast.IndexRange::checked(0, 0, 0).unwrap()
  } else {
    self.type_parameters().unwrap_or(@ast.IndexRange::checked(0, 0, 0).unwrap())
  }
  let (parameters, parameter_end, parameter_flags, closed) = self.signature_formals(
    anchor,
    index=kind == IndexSignature,
  )
  let mut end = parameter_end
  let mut flags = flags | parameter_flags
  let callable = kind is (FunctionType | ConstructorType)
  let result = if callable || self.current.kind is (Colon | Arrow) {
    if callable && self.current.kind != Arrow {
      flags = flags | @ast.RECOVERED
      Some(
        if closed {
          self.missing_type(end, "'=>'")
        } else {
          self.builder.error_node({ start: end, end, })
        },
      )
    } else {
      if !callable && self.current.kind == Arrow {
        ignore(self.expect(Colon, "':'"))
      }
      let anchor = self.current.span.end
      self.advance()
      let (result, result_end) = self.signature_result(anchor)
      end = result_end
      flags = flags | (self.builder.flags(result) & @ast.RECOVERED)
      Some(result)
    }
  } else {
    None
  }
  if !callable {
    end = self.type_member_end(end)
  }
  if self.diagnostics.length() > errors {
    flags = flags | @ast.RECOVERED
  }
  let id = self.builder.type_signature(
    kind,
    key,
    types,
    parameters,
    result,
    { start, end, },
    flags~,
  )
  (id, end)
}

///|
/// Parse signature formals without retaining a runtime binding name table.
fn Context::signature_formals(
  self : Context,
  anchor : Int32,
  index~ : Bool,
) -> (@ast.IndexRange, Int32, UInt32, Bool) raise {
  let base = self.scratch.length()
  let open = self.current
  let opened = if index {
    self.expect(LeftBracket, "'['")
  } else {
    self.expect(LeftParen, "'('")
  }
  if !opened {
    return (self.list(base), anchor, @ast.RECOVERED, false)
  }
  let closing : @lexer.TokenKind = if index { RightBracket } else { RightParen }
  let mut end = open.span.end
  let mut flags = 0U
  while self.current.kind != closing && self.current.kind != Eof {
    let parameter = self.formal_parameter(true)
    self.scratch_push(self.scratch, parameter.id)
    end = parameter.end
    flags = flags | (self.builder.flags(parameter.id) & @ast.RECOVERED)
    if self.current.kind != Comma {
      break
    }
    end = self.current.span.end
    self.advance()
  }
  let close = self.current
  let closed = self.expect(closing, if index { "']'" } else { "')'" })
  if closed {
    end = close.span.end
  } else {
    flags = flags | @ast.RECOVERED
  }
  (self.list(base), end, flags, closed)
}
