///|
/// Parse a strict class while retaining caller heritage grammar permissions.
fn Context::class_definition(
  self : Context,
  declaration~ : Bool,
) -> Parsed raise {
  let depth_base = self.depth
  self.enter()
  let frame = self.save_frame()
  let scratch_base = self.scratch.length()
  let quasi_base = self.quasi_scratch.length()
  let labels_base = self.labels.length()
  let names_base = self.parameter_scratch.length()
  let slots_base = self.parameter_slots.length()
  self.strict = true
  errdefer {
    self.restore_frame(frame)
    self.scratch.truncate(scratch_base)
    self.quasi_scratch.truncate(quasi_base)
    self.labels.truncate(labels_base)
    self.parameter_scratch.truncate(names_base)
    self.parameter_slots.truncate(slots_base)
    self.depth = depth_base
  }
  let value = self.class_contents(declaration~)
  self.restore_frame(frame)
  self.scratch.truncate(scratch_base)
  self.quasi_scratch.truncate(quasi_base)
  self.labels.truncate(labels_base)
  self.parameter_scratch.truncate(names_base)
  self.parameter_slots.truncate(slots_base)
  self.leave()
  value
}

///|
/// Names are strict bindings; heritage is a caller-parameterized LHS expression.
fn Context::class_contents(self : Context, declaration~ : Bool) -> Parsed raise {
  let token = self.current
  ignore(self.expect(KwClass, "'class'"))
  let name_token = self.current
  let name = if name_token.kind.is_identifier_name() &&
    name_token.kind != KwExtends {
    Some(self.binding_pattern().id)
  } else {
    if declaration {
      self.error(InvalidBindingIdentifier, name_token.span)
    }
    None
  }
  let mut super_class : @ast.NodeId? = None
  if self.current.kind == KwExtends {
    if (self.current.flags & @lexer.HAS_ESCAPE) != 0U {
      self.error(UnexpectedToken, self.current.span)
    }
    self.advance()
    let heritage = self.left_hand_side()
    if (heritage.facts & FACT_PRIVATE_NAME) != 0U {
      self.error(InvalidPrivateName, {
        start: heritage.start,
        end: heritage.end,
      })
    }
    super_class = Some(heritage.id)
  }
  let body = self.class_body()
  let span : @source.Span = { start: token.span.start, end: body.end, }
  let id = if declaration {
    self.builder.class_declaration(name, super_class, body.id, span)
  } else {
    self.builder.class_expression(name, super_class, body.id, span)
  }
  { id, start: span.start, end: span.end, facts: 0U, }
}

///|
/// Keep a dedicated member list; unsupported contents never become a valid empty class.
fn Context::class_body(self : Context) -> Parsed raise {
  let token = self.current
  if token.kind != LeftBrace {
    ignore(self.expect(LeftBrace, "'{'"))
    let span : @source.Span = {
      start: token.span.start,
      end: token.span.start,
    }
    let id = self.builder.class_body(
      self.builder.list([]),
      span,
      flags=@ast.RECOVERED,
    )
    return { id, start: span.start, end: span.end, facts: 0U, }
  }
  self.enter()
  self.advance()
  let scratch_base = self.scratch.length()
  let mut flags = 0U
  for ;; {
    match self.current.kind {
      Eof | RightBrace => break
      Semicolon => self.advance()
      _ => {
        self.scratch.push(self.unsupported_class_member())
        flags = @ast.RECOVERED
      }
    }
  }
  let end = if self.current.kind == RightBrace {
    let end = self.current.span.end
    self.advance()
    end
  } else {
    ignore(self.expect(RightBrace, "'}'"))
    flags = @ast.RECOVERED
    self.current.span.start
  }
  let span : @source.Span = { start: token.span.start, end, }
  let members = self.builder.list(self.scratch[scratch_base:])
  self.scratch.truncate(scratch_base)
  let id = self.builder.class_body(members, span, flags~)
  self.leave()
  { id, start: span.start, end: span.end, facts: 0U, }
}

///|
/// Bound unsupported member recovery and leave the outer class brace untouched.
fn Context::unsupported_class_member(self : Context) -> @ast.NodeId raise {
  let token = self.current
  self.error(UnsupportedSyntax, token.span)
  let mut braces = 0
  let mut end = token.span.start
  for ;; {
    let current = self.current
    if current.kind == Eof || (current.kind == RightBrace && braces == 0) {
      break
    }
    if current.kind is (TemplateHead | NoSubstitutionTemplate) {
      end = self.template_literal(false).end
      continue
    }
    if current.kind == LeftBrace {
      if braces >= self.max_depth - self.depth {
        raise ParseStop::WorkLimit
      }
      braces += 1
    } else if current.kind == RightBrace {
      braces -= 1
    }
    end = current.span.end
    self.advance()
    if braces == 0 && current.kind is (Semicolon | RightBrace) {
      break
    }
  }
  self.builder.error_node({ start: token.span.start, end, })
}
