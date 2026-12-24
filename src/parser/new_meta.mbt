///|
/// Read an exact unescaped meta property and its currently available context.
fn Context::meta_property(
  self : Context,
  keyword : @lexer.Token,
  is_new : Bool,
) -> Parsed raise {
  let meta = self.builder.identifier(keyword.span, role=Name)
  self.advance()
  let property_token = self.current
  let expected = if is_new { b"target" } else { b"meta" }
  let valid_name = property_token.kind.is_identifier_name() &&
    (property_token.flags & @lexer.HAS_ESCAPE) == 0U &&
    self.scanner.source().slice(property_token.span) == Some(expected[:])
  if !valid_name &&
    property_token.newline_before() &&
    module_recovery_anchor(property_token.kind) {
    let span : @source.Span = {
      start: keyword.span.start,
      end: property_token.span.start,
    }
    self.error(InvalidMetaProperty, span)
    return {
      id: self.builder.error_node(span),
      start: span.start,
      end: span.end,
      facts: 0U,
    }
  }
  let property = self.property_name()
  let span : @source.Span = { start: keyword.span.start, end: property.end, }
  let valid_context = if is_new {
    self.new_target
  } else {
    self.source_type == Module
  }
  let invalid = !valid_name ||
    !valid_context ||
    (keyword.flags & @lexer.HAS_ESCAPE) != 0U
  if invalid {
    self.error(InvalidMetaProperty, span)
  }
  let id = if (property.facts & (FACT_MISSING_PROPERTY | FACT_PRIVATE_MEMBER)) !=
    0U {
    self.builder.error_node(span)
  } else {
    self.builder.meta_property(
      meta,
      property.id,
      span,
      flags=if invalid { @ast.RECOVERED } else { 0U },
    )
  }
  { id, start: span.start, end: span.end, facts: 0U, }
}

///|
/// Parse right-recursive new heads with members preceding constructor arguments.
fn Context::new_expression(self : Context) -> Parsed raise {
  self.enter()
  let keyword = self.current
  self.advance()
  let result = if self.current.kind == Dot {
    self.meta_property(keyword, true)
  } else {
    let (callee, types) = self.suffix_with_types(self.member_primary(), false)
    if (callee.facts & FACT_PRIVATE_NAME) != 0U {
      self.error(InvalidPrivateName, { start: callee.start, end: callee.end, })
    }
    if self.current.kind == QuestionDot ||
      self.builder.kind(callee.id) == SuperExpression ||
      (callee.facts & FACT_NEW_FORBIDDEN) != 0U {
      self.error(InvalidNewCallee, {
        start: keyword.span.start,
        end: callee.end,
      })
    }
    let has_arguments = self.current.kind == LeftParen
    let (arguments, end) = if has_arguments {
      let arguments = self.arguments()
      (arguments.nodes, arguments.end)
    } else {
      (self.builder.list([]), types.map_or(callee.end, types => types.end))
    }
    let span : @source.Span = { start: keyword.span.start, end, }
    {
      id: self.builder.new_expression(
        callee.id,
        arguments,
        span,
        has_arguments~,
        types?=types.map(types => types.nodes),
        flags=types.map_or(0U, types => types.flags),
      ),
      start: span.start,
      end,
      facts: 0U,
    }
  }
  self.leave()
  result
}

///|
/// Parse meta or versioned phased import calls using the existing direct IDs.
fn Context::import_expression(self : Context) -> Parsed raise {
  let before = self.diagnostics.length()
  let keyword = self.current
  self.advance()
  let mut phase : @ast.ImportPhase = Evaluate
  if self.current.kind == Dot {
    self.charge(1)
    let property = self.lookahead()
    if property.kind is (KwSource | KwDefer) {
      self.advance()
      phase = if property.kind == KwSource { Source } else { Defer }
      if (phase == Source && self.source_phase == Disabled) ||
        (phase == Defer && self.deferred_imports == Disabled) {
        self.error(UnsupportedModuleExtension, property.span)
      }
      if (property.flags & @lexer.HAS_ESCAPE) != 0U {
        self.error(InvalidImportCall, {
          start: keyword.span.start,
          end: property.span.end,
        })
      }
      self.advance()
    } else {
      return self.meta_property(keyword, false)
    }
  }
  if self.current.kind != LeftParen {
    self.error(InvalidImportCall, keyword.span)
    return {
      id: self.builder.error_node(keyword.span),
      start: keyword.span.start,
      end: keyword.span.end,
      facts: 0U,
    }
  }
  let arguments = self.arguments(retain_list=false, module_call=true)
  let span : @source.Span = { start: keyword.span.start, end: arguments.end, }
  if arguments.count < 1 ||
    arguments.count > 2 ||
    arguments.has_spread ||
    (keyword.flags & @lexer.HAS_ESCAPE) != 0U ||
    (
      phase == Source &&
      self.source_phase == Tc39V1 &&
      (arguments.count != 1 || arguments.trailing_comma)
    ) {
    self.error(InvalidImportCall, span)
  }
  let source = match arguments.first {
    Some(id) => id
    None => self.builder.error_node({ start: span.end - 1, end: span.end - 1, })
  }
  {
    id: self.builder.import_expression(
      source,
      arguments.second,
      span,
      phase~,
      flags=if self.diagnostics.length() == before {
        0U
      } else {
        @ast.RECOVERED
      },
    ),
    start: span.start,
    end: span.end,
    facts: FACT_NEW_FORBIDDEN,
  }
}
