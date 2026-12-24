///|
/// Distinguish sloppy let references from the lexical declaration lookahead.
fn Context::let_is_identifier(self : Context) -> Bool raise ParseStop {
  self.charge(1)
  let next = self.lookahead()
  if next.kind is (LeftBracket | LeftBrace) {
    false
  } else {
    !next.kind.is_identifier_name() ||
    (next.kind.properties() & @lexer.CATEGORY_RESERVED) != 0U
  }
}

///|
/// Share ordinary declaration and for-head binding targets, including patterns.
fn Context::binding_identifier(
  self : Context,
  kind : @ast.VariableKind,
  for_head~ : Bool,
) -> Parsed raise {
  let token = self.current
  if token.kind is (LeftBracket | LeftBrace) {
    let pattern = self.binding_pattern(lexical=kind != Var)
    if kind is (Using | AwaitUsing) {
      self.error(InvalidBindingIdentifier, token.span)
      return {
        ..pattern,
        id: self.builder.error_node({ start: pattern.start, end: pattern.end, }),
        facts: 0U,
      }
    }
    return pattern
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
  self.error(InvalidBindingIdentifier, token.span)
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
/// Share ordinary/resource binding lists; the loop owner checks its production.
fn Context::variables(
  self : Context,
  for_head~ : Bool = false,
  ambient~ : Bool = false,
) -> Parsed raise {
  let token = self.current
  let kind : @ast.VariableKind = match token.kind {
    KwVar => Var
    KwLet => Let
    KwUsing => Using
    KwAwait => AwaitUsing
    _ => Const
  }
  if kind == AwaitUsing {
    self.check_static_await(token.span)
  }
  self.advance()
  if kind == AwaitUsing {
    self.advance()
  }
  let base = self.scratch.length()
  let names = self.parameter_scratch.length()
  let mut first_name = token
  let mut names_active = false
  let mut end = token.span.end
  let mut head_facts = FACT_DECLARATION |
    (if kind == Var { FACT_DECL_VAR } else { 0U }) |
    (if kind == Const { FACT_DECL_CONST } else { 0U }) |
    (if kind is (Using | AwaitUsing) { FACT_DECL_RESOURCE } else { 0U })
  let mut count = 0
  for ;; {
    let binding_token = self.current
    let binding = self.binding_identifier(kind, for_head~)
    if kind != Var {
      if count == 0 && (binding.facts & FACT_IDENTIFIER) != 0U {
        first_name = binding_token
      } else {
        // A single direct name cannot duplicate itself. Start the shared name
        // slice only for a pattern or a second declarator, reusing raw tokens.
        if !names_active && count > 0 {
          self.scratch_push(self.parameter_scratch, first_name)
        }
        names_active = true
        if (binding.facts & FACT_IDENTIFIER) != 0U {
          self.scratch_push(self.parameter_scratch, binding_token)
        } else {
          self.collect_parameter_names(binding.id)
        }
      }
    }
    if count == 0 && (binding.facts & FACT_IDENTIFIER) != 0U {
      head_facts = head_facts | FACT_DECL_SIMPLE
    }
    count += 1
    let mut initializer : @ast.NodeId? = None
    let annotation = if self.current.kind == Colon && self.lang.is_typescript() {
      let colon_end = self.current.span.end
      self.advance()
      let (annotation, type_end) = self.type_annotation(colon_end)
      end = type_end
      Some(annotation)
    } else {
      end = binding.end
      None
    }
    if self.current.kind == Equals {
      self.advance()
      let value = self.expression(2, allow_in=!for_head)
      if ambient &&
        (
          kind != Const ||
          annotation is Some(_) ||
          !self.ambient_const_initializer(value.id)
        ) {
        self.error(UnexpectedToken, { start: value.start, end: value.end, })
      }
      initializer = Some(value.id)
      end = value.end
      head_facts = head_facts | FACT_DECL_INITIALIZED
    } else if !for_head &&
      !ambient &&
      (
        (
          kind is (Const | Using | AwaitUsing) &&
          (binding.facts & FACT_IDENTIFIER) != 0U
        ) ||
        (binding.facts & FACT_PATTERN_COVER) != 0U
      ) {
      self.error(MissingInitializer, { start: binding.start, end: binding.end, })
    }
    if initializer is None &&
      (
        (
          kind is (Const | Using | AwaitUsing) &&
          (binding.facts & FACT_IDENTIFIER) != 0U
        ) ||
        (binding.facts & FACT_PATTERN_COVER) != 0U
      ) {
      head_facts = head_facts | FACT_DECL_MISSING_INITIALIZER
    }
    let span : @source.Span = { start: binding.start, end, }
    let declaration = match annotation {
      Some(annotation) =>
        self.builder.typed_declarator(
          binding.id,
          annotation,
          initializer,
          span,
          flags=self.builder.flags(annotation) & @ast.RECOVERED,
        )
      None => self.builder.declarator(binding.id, initializer, span)
    }
    self.scratch_push(self.scratch, declaration)
    if self.current.kind != Comma {
      break
    }
    self.advance()
  }
  let declarations = self.list(base)
  if names_active {
    self.validate_parameter_names(
      names,
      duplicates=true,
      strict_names=false,
      duplicate_code=DuplicateBinding,
    )
    self.parameter_scratch.truncate(names)
  }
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
