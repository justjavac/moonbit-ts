///|
/// Distinguish sloppy let references from the lexical declaration lookahead.
fn Context::let_is_identifier(self : Context) -> Bool raise ParseStop {
  self.charge(1)
  let next = self.scanner.peek()
  if next.kind is (LeftBracket | LeftBrace) {
    false
  } else {
    !next.kind.is_identifier_name() ||
    (next.kind.properties() & @lexer.CATEGORY_RESERVED) != 0U
  }
}

///|
/// Parse the ordinary BindingIdentifier hook; full patterns arrive in P2-03.
fn Context::binding_identifier(
  self : Context,
  kind : @ast.VariableKind,
  for_head~ : Bool,
) -> Parsed raise {
  let token = self.current
  if !for_head && token.kind is (LeftBracket | LeftBrace) {
    return self.binding_pattern(lexical=kind != Var)
  }
  if self.identifier_allowed(token) {
    if (kind != Var && token.kind == KwLet) ||
      (self.reference_facts(token) & FACT_RESTRICTED_TARGET) != 0U {
      self.error(InvalidBindingIdentifier, token.span)
    }
    self.advance()
    return {
      id: self.builder.identifier(token.span, role=Binding),
      start: token.span.start,
      end: token.span.end,
      facts: FACT_IDENTIFIER,
    }
  }
  self.error(
    if token.kind is (LeftBracket | LeftBrace) {
      UnsupportedSyntax
    } else {
      InvalidBindingIdentifier
    },
    token.span,
  )
  let missing = token.kind
    is (Eof | Comma | Equals | Semicolon | RightBrace | RightParen) ||
    (for_head && token.kind == KwIn)
  if !missing {
    self.advance()
  }
  let span : @source.Span = {
    start: token.span.start,
    end: if missing {
      token.span.start
    } else {
      token.span.end
    },
  }
  {
    id: self.builder.error_node(span),
    start: span.start,
    end: span.end,
    facts: 0U,
  }
}

///|
/// Parse an ordinary declaration list; a for head owns semicolon/init checks.
fn Context::variables(self : Context, for_head~ : Bool = false) -> Parsed raise {
  let token = self.current
  let kind : @ast.VariableKind = match token.kind {
    KwVar => Var
    KwLet => Let
    _ => Const
  }
  self.advance()
  let base = self.scratch.length()
  let mut end = token.span.end
  let mut head_facts = FACT_DECLARATION |
    (if kind == Var { FACT_DECL_VAR } else { 0U }) |
    (if kind == Const { FACT_DECL_CONST } else { 0U })
  let mut count = 0
  for ;; {
    let binding = self.binding_identifier(kind, for_head~)
    if count == 0 && (binding.facts & FACT_IDENTIFIER) != 0U {
      head_facts = head_facts | FACT_DECL_SIMPLE
    }
    count += 1
    let mut initializer : @ast.NodeId? = None
    end = binding.end
    if self.current.kind == Equals {
      self.advance()
      let value = self.expression(2, allow_in=!for_head)
      initializer = Some(value.id)
      end = value.end
      head_facts = head_facts | FACT_DECL_INITIALIZED
    } else if !for_head &&
      (
        (kind == Const && (binding.facts & FACT_IDENTIFIER) != 0U) ||
        (binding.facts & FACT_PATTERN_COVER) != 0U
      ) {
      self.error(MissingInitializer, { start: binding.start, end: binding.end, })
    }
    if kind == Const &&
      initializer is None &&
      (binding.facts & FACT_IDENTIFIER) != 0U {
      head_facts = head_facts | FACT_DECL_MISSING_INITIALIZER
    }
    let declaration = self.builder.declarator(binding.id, initializer, {
      start: binding.start,
      end,
    })
    self.scratch.push(declaration)
    if self.current.kind != Comma {
      break
    }
    self.advance()
  }
  let declarations = self.list(base)
  if !for_head {
    end = self.semicolon(end)
  }
  let span : @source.Span = { start: token.span.start, end, }
  if count > 1 {
    head_facts = head_facts | FACT_DECL_MULTIPLE
  }
  {
    id: self.builder.variables(kind, declarations, span),
    start: span.start,
    end: span.end,
    facts: if for_head {
      head_facts
    } else {
      0U
    },
  }
}
