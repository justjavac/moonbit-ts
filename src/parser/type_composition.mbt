///|
/// A complete type starts with the loosest binding level.
fn Context::type_annotation(
  self : Context,
  anchor : Int32,
  conditionals~ : Bool = true,
) -> (@ast.NodeId, Int32) raise {
  self.enter()
  let result = if self.type_callable_start() {
    self.callable_type()
  } else {
    let (check, end) = self.type_composition(anchor, union=true, conditionals~)
    if conditionals &&
      self.current.kind == KwExtends &&
      !self.current.newline_before() &&
      self.builder.kind(check) != ErrorNode {
      self.conditional_type(check)
    } else {
      (check, end)
    }
  }
  self.leave()
  result
}

///|
/// Build one flat union or intersection list only when its separator appears.
fn Context::type_composition(
  self : Context,
  anchor : Int32,
  union~ : Bool,
  conditionals~ : Bool,
) -> (@ast.NodeId, Int32) raise {
  let first = self.current
  let separator : @lexer.TokenKind = if union { BitOr } else { BitAnd }
  let leading = first.kind == separator
  if leading {
    self.advance()
  }
  let (child, end) = if leading {
    self.type_operator_part(first.span.end, union, conditionals)
  } else {
    self.type_constituent(anchor, union, conditionals)
  }
  if !leading && self.current.kind != separator {
    return (child, end)
  }
  let base = self.scratch.length()
  self.scratch_push(self.scratch, child)
  let mut end = end
  let mut flags = self.builder.flags(child) & @ast.RECOVERED
  while self.current.kind == separator {
    let anchor = self.current.span.end
    self.advance()
    let (part, part_end) = self.type_operator_part(anchor, union, conditionals)
    self.scratch_push(self.scratch, part)
    end = part_end
    flags = flags | (self.builder.flags(part) & @ast.RECOVERED)
  }
  let members = self.list(base)
  let span : @source.Span = { start: first.span.start, end, }
  let id = if union {
    self.builder.union_type(members, span, flags~)
  } else {
    self.builder.intersection_type(members, span, flags~)
  }
  (id, end)
}

///|
fn Context::type_operator_part(
  self : Context,
  anchor : Int32,
  union : Bool,
  conditionals : Bool,
) -> (@ast.NodeId, Int32) raise {
  if self.type_callable_start() {
    let (id, end) = self.callable_type()
    self.diagnostics.push(
      @diagnostics.Diagnostic(ExpectedToken, self.builder.span(id), parameters=[
        Text(
          if union {
            "parentheses around callable union member"
          } else {
            "parentheses around callable intersection member"
          },
        ),
      ]),
    )
    self.builder.recover_node(id)
    (id, end)
  } else {
    self.type_constituent(anchor, union, conditionals)
  }
}

///|
fn Context::type_constituent(
  self : Context,
  anchor : Int32,
  union : Bool,
  conditionals : Bool,
) -> (@ast.NodeId, Int32) raise {
  if union {
    self.type_composition(anchor, union=false, conditionals~)
  } else {
    self.type_prefix(anchor, conditionals)
  }
}

///|
/// Prefix words bind to the full postfix operand but stop before `&` or `|`.
fn Context::type_prefix(
  self : Context,
  anchor : Int32,
  conditionals : Bool,
) -> (@ast.NodeId, Int32) raise {
  let token = self.current
  if token.kind == KwInfer {
    return self.infer_type(conditionals)
  }
  let operator : @ast.TypeOperator? = match token.kind {
    KwKeyof => Some(Keyof)
    KwUnique => Some(Unique)
    KwReadonly => Some(Readonly)
    _ => None
  }
  guard operator is Some(operator) else { return self.type_postfix(anchor) }
  if (token.flags & @lexer.HAS_ESCAPE) != 0U {
    self.error(InvalidIdentifierEscape, token.span)
  }
  self.enter()
  self.advance()
  let (child, end) = self.type_prefix(token.span.end, conditionals)
  self.leave()
  let flags = self.builder.flags(child) & @ast.RECOVERED
  let id = self.builder.type_operator(
    operator,
    child,
    { start: token.span.start, end, },
    flags~,
  )
  (id, end)
}

///|
/// Array and indexed access suffixes attach only on the same line.
fn Context::type_postfix(
  self : Context,
  anchor : Int32,
) -> (@ast.NodeId, Int32) raise {
  let start = self.current.span.start
  let (first, first_end) = self.type_primary(anchor)
  let mut child = first
  let mut end = first_end
  while end > start &&
        self.current.kind == LeftBracket &&
        !self.current.newline_before() {
    let bracket = self.current.span
    self.advance()
    let mut flags = self.builder.flags(child) & @ast.RECOVERED
    let index = if self.index_type_start() {
      let (index, index_end) = self.type_annotation(bracket.end)
      end = index_end
      flags = flags | (self.builder.flags(index) & @ast.RECOVERED)
      Some(index)
    } else {
      end = bracket.end
      None
    }
    let close = self.current.span
    let closed = self.expect(RightBracket, "']'")
    if closed {
      end = close.end
    } else {
      flags = flags | @ast.RECOVERED
    }
    let span : @source.Span = { start, end, }
    child = match index {
      Some(index) =>
        self.builder.indexed_access_type(child, index, span, flags~)
      None => self.builder.array_type(child, span, flags~)
    }
    if !closed {
      break
    }
  }
  (child, end)
}

///|
fn Context::type_primary(
  self : Context,
  anchor : Int32,
) -> (@ast.NodeId, Int32) raise {
  let token = self.current
  match token.kind {
    LeftBracket => self.tuple_type()
    LeftBrace => self.object_type()
    NoSubstitutionTemplate | TemplateHead => {
      let template = self.template_form(false, types=true)
      (template.id, template.end)
    }
    KwTypeof if self.lookahead().kind == KwImport =>
      self.import_type(value_query=true)
    KwTypeof => self.type_query()
    KwImport => self.import_type(value_query=false)
    KwThis if self.is_type_predicate_start() =>
      self.type_predicate(asserts=false)
    KwAsserts if self.is_asserts_predicate_start() =>
      self.type_predicate(asserts=true)
    LeftParen => {
      self.advance()
      let (child, child_end) = self.type_annotation(token.span.end)
      let close = self.current
      let closed = self.expect(RightParen, "')'")
      let end = if closed { close.span.end } else { child_end }
      let flags = (self.builder.flags(child) & @ast.RECOVERED) |
        (if closed { 0U } else { @ast.RECOVERED })
      (
        self.builder.parenthesized_type(
          child,
          { start: token.span.start, end, },
          flags~,
        ),
        end,
      )
    }
    NumericLiteral | BigIntLiteral | StringLiteral | KwTrue | KwFalse => {
      if token.kind is (KwTrue | KwFalse) &&
        (token.flags & @lexer.HAS_ESCAPE) != 0U {
        self.error(InvalidIdentifierEscape, token.span)
      }
      let literal = self.literal(token)
      self.advance()
      (self.builder.literal_type(literal, token.span), token.span.end)
    }
    Minus if self.lookahead().kind is (NumericLiteral | BigIntLiteral) => {
      self.advance()
      let operand = self.current
      let value = self.literal(operand)
      self.advance()
      let span : @source.Span = {
        start: token.span.start,
        end: operand.span.end,
      }
      let literal = self.builder.unary(value, Negate, span)
      (self.builder.literal_type(literal, span), span.end)
    }
    _ => self.basic_type_annotation(anchor)
  }
}
