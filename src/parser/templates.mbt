///|
/// Keep validated source delimiters and escape facts without decoding TV/TRV.
fn Context::template_quasi(
  self : Context,
  token : @lexer.Token,
  role : @ast.TemplateRole,
  tagged : Bool,
) -> @ast.NodeId raise @ast.AstError {
  let invalid_escape = (token.flags & @lexer.INVALID_ESCAPE) != 0U
  if invalid_escape && !tagged {
    self.error(InvalidTemplateEscape, token.span)
  }
  let raw : @source.Span = {
    start: token.span.start + 1,
    end: token.span.end - (if role is (Head | Middle) { 2 } else { 1 }),
  }
  self.builder.template_element(raw, role, token.span, invalid_escape~)
}

///|
/// Store a missing final quasi with explicit recovery rather than invalid ranges.
fn Context::missing_template_tail(
  self : Context,
  position : Int32,
) -> @ast.NodeId raise @ast.AstError {
  let empty : @source.Span = { start: position, end: position, }
  self.builder.template_element(
    empty,
    Tail,
    empty,
    flags=@ast.SYNTHETIC | @ast.RECOVERED,
  )
}

///|
/// Parse substitutions using Div, then reinterpret only their consumed closing brace.
fn Context::template_literal(self : Context, tagged : Bool) -> Parsed raise {
  self.enter()
  let literal = self.template_form(tagged, types=false)
  self.leave()
  literal
}

///|
/// Use the same lexical continuation for runtime and type substitutions.
fn Context::template_form(
  self : Context,
  tagged : Bool,
  types~ : Bool,
) -> Parsed raise {
  let first = self.current
  let expression_base = self.scratch.length()
  let quasi_base = self.quasi_scratch.length()
  let substitutions = first.kind == TemplateHead
  let errors = self.diagnostics.length()
  self.scratch_push(
    self.quasi_scratch,
    self.template_quasi(
      first,
      if substitutions {
        Head
      } else {
        NoSubstitution
      },
      tagged,
    ),
  )
  let mut end = first.span.end
  let mut recovered = false
  self.advance()
  if substitutions {
    for ;; {
      let (substitution, substitution_end) = if types {
        self.type_annotation(end)
      } else {
        let expression = self.expression(1)
        (expression.id, expression.end)
      }
      self.scratch_push(self.scratch, substitution)
      end = substitution_end
      if self.current.kind != RightBrace {
        ignore(self.expect(RightBrace, "'}' in template substitution"))
        end = self.current.span.start
        self.scratch_push(self.quasi_scratch, self.missing_template_tail(end))
        recovered = true
        break
      }
      guard self.scanner.rescan_template(self.current) is Some(token) else {
        raise @ast.AstError::InvalidPayload
      }
      self.speculative_bytes()
      self.current = token
      end = token.span.end
      if token.kind is (TemplateMiddle | TemplateTail) {
        self.scratch_push(
          self.quasi_scratch,
          self.template_quasi(
            token,
            if token.kind == TemplateTail {
              Tail
            } else {
              Middle
            },
            tagged,
          ),
        )
        self.advance()
        if token.kind == TemplateTail {
          break
        }
      } else {
        self.scratch_push(self.quasi_scratch, self.missing_template_tail(end))
        recovered = true
        if token.kind != Eof {
          self.advance()
        }
        break
      }
    }
  }
  let expressions = self.list(expression_base)
  let quasis = self.builder.list(self.quasi_scratch[quasi_base:])
  self.quasi_scratch.truncate(quasi_base)
  let span : @source.Span = { start: first.span.start, end, }
  let flags = if recovered || (types && self.diagnostics.length() > errors) {
    @ast.RECOVERED
  } else {
    0U
  }
  let id = if types {
    self.builder.template_literal_type(quasis, expressions, span, flags~)
  } else {
    self.builder.template_literal(quasis, expressions, span, flags~)
  }
  { id, start: span.start, end, facts: 0U, }
}

///|
/// A tag is a Member/Call continuation; grouping already ended any previous chain.
fn Context::tagged_template(
  self : Context,
  tag : Parsed,
  types? : ExpressionTypeArguments,
) -> Parsed raise {
  let quasi = self.template_literal(true)
  let span : @source.Span = { start: tag.start, end: quasi.end, }
  {
    id: self.builder.tagged_template(
      tag.id,
      quasi.id,
      span,
      types?=types.map(types => types.nodes),
      flags=types.map_or(0U, types => types.flags),
    ),
    start: span.start,
    end: span.end,
    facts: tag.facts & FACT_NEW_FORBIDDEN,
  }
}
