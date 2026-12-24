///|
fn Context::is_type_predicate_start(self : Context) -> Bool raise ParseStop {
  let next = self.lookahead()
  next.kind == KwIs && !next.newline_before()
}

///|
fn Context::is_asserts_predicate_start(self : Context) -> Bool raise ParseStop {
  let next = self.lookahead()
  next.kind.is_identifier_name() && !next.newline_before()
}

///|
/// Read a return annotation while recognizing the identifier in `x is T`.
fn Context::optional_return_type(self : Context) -> @ast.NodeId? raise {
  if self.current.kind != Colon {
    return None
  }
  let anchor = self.current.span.end
  self.advance()
  Some(self.signature_result(anchor).0)
}

///|
fn Context::signature_result(
  self : Context,
  anchor : Int32,
) -> (@ast.NodeId, Int32) raise {
  let token = self.current
  if token.kind != KwAsserts &&
    (token.kind == KwThis || self.identifier_allowed(token)) &&
    self.is_type_predicate_start() {
    self.type_predicate(asserts=false)
  } else {
    self.type_annotation(anchor)
  }
}

///|
fn Context::type_predicate(
  self : Context,
  asserts~ : Bool,
) -> (@ast.NodeId, Int32) raise {
  let start = self.current.span.start
  let mut flags = 0U
  let mut end = self.current.span.end
  if asserts {
    flags = @ast.ASSERTS_PREDICATE
    self.advance()
  }
  let token = self.current
  let target = if token.kind == KwThis {
    end = token.span.end
    self.type_keyword(This).0
  } else if self.identifier_allowed(token) {
    end = token.span.end
    self.advance()
    self.builder.identifier(token.span)
  } else {
    flags = flags | @ast.RECOVERED
    self.missing_type(end, "a predicate parameter")
  }
  let annotation = if self.current.kind == KwIs {
    let anchor = self.current.span.end
    self.advance()
    let (annotation, annotation_end) = self.type_annotation(anchor)
    end = annotation_end
    flags = flags | (self.builder.flags(annotation) & @ast.RECOVERED)
    Some(annotation)
  } else {
    None
  }
  (
    self.builder.type_predicate(target, annotation, { start, end, }, flags~),
    end,
  )
}
