///|
/// Read a relational-precedence assertion with a type on its right.
fn Context::type_assertion_suffix(
  self : Context,
  operand : Parsed,
) -> Parsed raise {
  let token = self.current
  if (token.flags & @lexer.HAS_ESCAPE) != 0U {
    self.error(InvalidEscapedOperator, token.span)
  }
  self.advance()
  let (annotation, end) = self.type_annotation(token.span.end)
  let span : @source.Span = { start: operand.start, end, }
  let kind : @ast.NodeKind = if token.kind == KwAs {
    AsExpression
  } else {
    SatisfiesExpression
  }
  let flags = self.builder.flags(annotation) & @ast.RECOVERED
  let id = self.builder.type_assertion(
    kind,
    operand.id,
    annotation,
    span,
    flags~,
  )
  { id, start: span.start, end, facts: assertion_target_facts(operand), }
}

///|
/// Read the non-JSX angle form in the unary grammar.
fn Context::angle_type_assertion(self : Context) -> Parsed raise {
  self.enter()
  let open = self.current.span
  self.advance()
  let (annotation, type_end) = self.type_annotation(open.end)
  let (_, close_flags) = self.type_close(type_end)
  let operand = self.unary()
  let span : @source.Span = { start: open.start, end: operand.end, }
  let flags = close_flags |
    (
      (self.builder.flags(annotation) | self.builder.flags(operand.id)) &
      @ast.RECOVERED
    )
  let id = self.builder.type_assertion(
    TypeAssertionExpression,
    operand.id,
    annotation,
    span,
    flags~,
  )
  self.leave()
  {
    id,
    start: span.start,
    end: span.end,
    facts: FACT_UNARY | assertion_target_facts(operand),
  }
}

///|
fn assertion_target_facts(operand : Parsed) -> UInt32 {
  if (operand.facts & (FACT_ASSIGNABLE | FACT_ASSERTION_TARGET)) != 0U {
    FACT_ASSERTION_TARGET | (operand.facts & FACT_RESTRICTED_TARGET)
  } else {
    0U
  }
}

///|
/// Preserve operand facts needed for target and private-member checks.
fn Context::non_null_assertion(
  self : Context,
  operand : Parsed,
) -> Parsed raise {
  let span : @source.Span = {
    start: operand.start,
    end: self.current.span.end,
  }
  self.advance()
  let flags = self.builder.flags(operand.id) & @ast.RECOVERED
  let id = self.builder.non_null(operand.id, span, flags~)
  let facts = operand.facts &
    (
      FACT_ASSIGNABLE |
      FACT_IDENTIFIER |
      FACT_RESTRICTED_TARGET |
      FACT_PRIVATE_MEMBER |
      FACT_NEW_FORBIDDEN
    )
  { id, start: span.start, end: span.end, facts, }
}

///|
#valtype
priv struct ExpressionTypeArguments {
  nodes : @ast.IndexRange
  end : Int32
  flags : UInt32
}

///|
/// Keep a comparison when the following token can start its right operand.
fn Context::can_follow_expression_type_arguments(self : Context) -> Bool {
  let token = self.current
  match token.kind {
    LeftParen | TemplateHead | NoSubstitutionTemplate => true
    LessThan | Plus | Minus => false
    kind if is_type_close(kind) => false
    _ if token.newline_before() || token.kind is (KwAs | KwSatisfies) => true
    kind if kind.operator() is Some(_) => true
    kind if kind.unary_operator() is Some(_) ||
      kind.update_operator() is Some(_) => false
    LeftBracket
    | LeftBrace
    | StringLiteral
    | NumericLiteral
    | BigIntLiteral
    | RegExpLiteral
    | PrivateIdentifier
    | KwTrue
    | KwFalse
    | KwNull
    | KwThis
    | KwSuper
    | KwClass
    | KwFunction
    | KwNew
    | KwImport
    | KwAwait
    | KwYield
    | At => false
    _ => !self.identifier_allowed(token)
  }
}

///|
/// A speculative outer list needs a single greater-than at its own boundary.
fn Context::try_expression_type_arguments(
  self : Context,
  class_heritage~ : Bool = false,
) -> ExpressionTypeArguments? raise {
  let checkpoint = self.checkpoint()
  if self.current.kind == ShiftLeft {
    if self.scanner.rescan_type_open(self.current) is Some(open) {
      self.speculative_bytes()
      self.current = open
    } else {
      self.rewind(checkpoint)
      return None
    }
  }
  let (nodes, _, flags) = self.type_argument_items()
  if self.current.kind == GreaterThan {
    let end = self.current.span.end
    self.advance()
    if (class_heritage && self.current.kind is (LeftBrace | KwImplements)) ||
      self.can_follow_expression_type_arguments() {
      self.commit(checkpoint)
      return Some({ nodes, end, flags, })
    }
  }
  self.rewind(checkpoint)
  None
}

///|
fn Context::instantiate(
  self : Context,
  operand : Parsed,
  types : ExpressionTypeArguments,
) -> Parsed raise {
  let span : @source.Span = { start: operand.start, end: types.end, }
  let id = self.builder.instantiation(
    operand.id,
    types.nodes,
    span,
    flags=types.flags,
  )
  {
    id,
    start: span.start,
    end: span.end,
    facts: operand.facts & FACT_NEW_FORBIDDEN,
  }
}
