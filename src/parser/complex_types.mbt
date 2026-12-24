///|
/// Distinguish an index type from a bracket missing its closing delimiter.
fn Context::index_type_start(self : Context) -> Bool raise ParseStop {
  let kind = self.current.kind
  match kind {
    LeftBracket
    | LeftBrace
    | LeftParen
    | LessThan
    | BitOr
    | BitAnd
    | NumericLiteral
    | BigIntLiteral
    | StringLiteral
    | KwTrue
    | KwFalse
    | KwNull
    | KwThis
    | KwVoid
    | KwTypeof
    | KwNew
    | NoSubstitutionTemplate
    | TemplateHead
    | KwImport => true
    Minus => self.lookahead().kind is (NumericLiteral | BigIntLiteral)
    _ =>
      kind.is_identifier_name() &&
      (kind.properties() & @lexer.CATEGORY_RESERVED) == 0U
  }
}

///|
/// Read the separator as a keyword while preserving recovery progress.
fn Context::type_extends(self : Context) -> Int32 raise ParseStop {
  let token = self.current
  if (token.flags & @lexer.HAS_ESCAPE) != 0U {
    self.error(InvalidIdentifierEscape, token.span)
  }
  self.advance()
  token.span.end
}

///|
/// Conditional types bind outside unions. The constraint disallows an outer conditional.
fn Context::conditional_type(
  self : Context,
  check : @ast.NodeId,
) -> (@ast.NodeId, Int32) raise {
  let errors = self.diagnostics.length()
  let start = self.builder.span(check).start
  let anchor = self.type_extends()
  let (constraint, constraint_end) = self.type_annotation(
    anchor,
    conditionals=false,
  )
  let question = self.current.span
  let (consequent, consequent_end) = if self.expect(QuestionMark, "'?'") {
    self.type_annotation(question.end)
  } else {
    (
      self.builder.error_node({ start: constraint_end, end: constraint_end, }),
      constraint_end,
    )
  }
  let colon = self.current.span
  let (alternate, end) = if self.expect(Colon, "':'") {
    self.type_annotation(colon.end)
  } else {
    (
      self.builder.error_node({ start: consequent_end, end: consequent_end, }),
      consequent_end,
    )
  }
  let flags = (
      self.builder.flags(check) |
      self.builder.flags(constraint) |
      self.builder.flags(consequent) |
      self.builder.flags(alternate)
    ) &
    @ast.RECOVERED
  let flags = flags |
    (if self.diagnostics.length() != errors { @ast.RECOVERED } else { 0U })
  (
    self.builder.conditional_type(
      check,
      constraint,
      consequent,
      alternate,
      { start, end, },
      flags~,
    ),
    end,
  )
}

///|
/// `infer T extends U ? X : Y` can make `extends` part of the outer conditional.
fn Context::infer_constraint(
  self : Context,
  conditionals : Bool,
) -> (@ast.NodeId, Int32)? raise {
  if self.current.kind != KwExtends {
    return None
  }
  if !conditionals {
    let anchor = self.type_extends()
    return Some(self.type_annotation(anchor, conditionals=false))
  }
  let checkpoint = self.checkpoint()
  let constraint = {
    errdefer self.rewind(checkpoint)
    let anchor = self.type_extends()
    self.type_annotation(anchor, conditionals=false)
  }
  if self.current.kind == QuestionMark {
    self.rewind(checkpoint)
    None
  } else {
    self.commit(checkpoint)
    Some(constraint)
  }
}

///|
fn Context::infer_type(
  self : Context,
  conditionals : Bool,
) -> (@ast.NodeId, Int32) raise {
  let prefix = self.current
  let errors = self.diagnostics.length()
  if (prefix.flags & @lexer.HAS_ESCAPE) != 0U {
    self.error(InvalidIdentifierEscape, prefix.span)
  }
  self.advance()
  let token = self.current
  let (name, start, name_end) = if self.identifier_allowed(token) {
    self.advance()
    (
      self.builder.identifier(token.span, role=Binding),
      token.span.start,
      token.span.end,
    )
  } else {
    let anchor = prefix.span.end
    (self.missing_type(anchor, "a type parameter name"), anchor, anchor)
  }
  let (constraint, end, constraint_flags) = match
    self.infer_constraint(conditionals) {
    Some((constraint, end)) =>
      (Some(constraint), end, self.builder.flags(constraint))
    None => (None, name_end, 0U)
  }
  let flags = (constraint_flags & @ast.RECOVERED) |
    (if self.diagnostics.length() != errors { @ast.RECOVERED } else { 0U })
  let parameter = self.builder.type_parameter(
    name,
    constraint,
    None,
    { start, end, },
    flags~,
  )
  (
    self.builder.infer_type(
      parameter,
      { start: prefix.span.start, end, },
      flags~,
    ),
    end,
  )
}
