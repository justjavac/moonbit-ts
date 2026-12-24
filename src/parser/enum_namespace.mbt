///|
/// Recognize enum and contextual namespace prefixes in TypeScript statements.
fn Context::starts_enum_namespace(self : Context) -> Bool raise ParseStop {
  if !self.lang.is_typescript() ||
    (self.current.flags & @lexer.HAS_ESCAPE) != 0U {
    return false
  }
  match self.current.kind {
    KwEnum => true
    KwConst => {
      self.charge(1)
      let next = self.lookahead()
      next.kind == KwEnum && (next.flags & @lexer.HAS_ESCAPE) == 0U
    }
    KwNamespace | KwModule => {
      self.charge(1)
      let next = self.lookahead()
      !next.newline_before() &&
      (
        self.identifier_allowed(next) ||
        (self.current.kind == KwModule && next.kind == StringLiteral)
      )
    }
    _ => false
  }
}

///|
/// Parse a required declaration name without consuming a recovery delimiter.
fn Context::enum_namespace_name(
  self : Context,
  anchor : Int32,
  segment~ : Bool = false,
) -> (@ast.NodeId, Int32) raise {
  let token = self.current
  if (if segment {
      token.kind.is_identifier_name()
    } else {
      self.identifier_allowed(token)
    }) {
    self.advance()
    (
      self.builder.identifier(
        token.span,
        role=if segment { Name } else { Binding },
      ),
      token.span.end,
    )
  } else {
    (self.missing_type(anchor, "a declaration name"), anchor)
  }
}

///|
/// Parse a possibly computed enum name and its assignment-expression initializer.
fn Context::enum_member(self : Context) -> @ast.NodeId raise {
  let start = self.current.span.start
  let before = self.diagnostics.length()
  let token = self.current
  let computed = token.kind == LeftBracket
  let (name, key_end) = if computed {
    self.advance()
    let key = self.expression(2)
    let close = self.current.span
    let end = if self.expect(RightBracket, "']'") { close.end } else { key.end }
    (key.id, end)
  } else if token.kind is (StringLiteral | NumericLiteral | BigIntLiteral) {
    let literal = self.literal(token)
    self.advance()
    (literal, token.span.end)
  } else if token.kind == PrivateIdentifier {
    self.error(UnexpectedToken, token.span)
    self.advance()
    (self.builder.error_node(token.span), token.span.end)
  } else {
    let name = self.property_name()
    (name.id, name.end)
  }
  let mut end = key_end
  let value = if self.current.kind == Equals {
    let equals = self.current.span
    self.advance()
    let initializer = self.expression(2)
    if initializer.start == initializer.end &&
      self.builder.kind(initializer.id) == ErrorNode {
      end = equals.end
      Some(self.builder.error_node({ start: end, end, }))
    } else {
      end = initializer.end
      Some(initializer.id)
    }
  } else {
    None
  }
  let mut flags = if computed { @ast.COMPUTED_ENUM_MEMBER } else { 0U }
  if self.diagnostics.length() != before {
    flags = flags | @ast.RECOVERED
  }
  self.builder.enum_member(name, value, { start, end, }, flags~)
}

///|
/// Keep the member list and stop recovery before the next declaration.
fn Context::enum_declaration(self : Context) -> Parsed raise {
  self.enter()
  let before = self.diagnostics.length()
  let start = self.current.span.start
  let mut flags = 0U
  if self.current.kind == KwConst {
    flags = @ast.CONST_ENUM
    self.advance()
  }
  let keyword = self.current
  if !self.expect(KwEnum, "'enum'") && keyword.kind == KwEnum {
    self.advance()
  }
  let (name, name_end) = self.enum_namespace_name(keyword.span.end)
  let mut end = name_end
  let base = self.scratch.length()
  let open = self.current.span
  if self.expect(LeftBrace, "'{'") {
    end = open.end
    while !(self.current.kind is (RightBrace | Eof)) {
      if self.current.newline_before() &&
        module_recovery_anchor(self.current.kind) {
        self.charge(1)
        if !(self.lookahead().kind is (Comma | Equals | RightBrace)) {
          break
        }
      }
      let at = self.current.span.start
      let entry = self.enum_member()
      self.scratch_push(self.scratch, entry)
      end = self.builder.span(entry).end
      if self.current.kind == Comma {
        end = self.current.span.end
        self.advance()
      } else if self.current.kind is (RightBrace | Eof) {
        break
      } else {
        ignore(self.expect(Comma, "','"))
        if self.current.span.start == at {
          self.advance()
        }
      }
    }
    let close = self.current.span
    if self.expect(RightBrace, "'}'") {
      end = close.end
    }
  }
  let members = self.list(base)
  if self.diagnostics.length() != before {
    flags = flags | @ast.RECOVERED
  }
  let id = self.builder.enum_declaration(name, members, { start, end, }, flags~)
  self.leave()
  { id, start, end, facts: 0U, }
}

///|
/// Parse a namespace, legacy internal module, or ambient augmentation.
fn Context::enum_or_namespace(self : Context, ambient : Bool) -> Parsed raise {
  match self.current.kind {
    KwEnum | KwConst => self.enum_declaration()
    _ => {
      let token = self.current
      let form : @ast.NamespaceForm = match token.kind {
        KwModule => ModuleKeyword
        KwGlobal => GlobalAugmentation
        _ => NamespaceKeyword
      }
      if form != GlobalAugmentation {
        self.advance()
      }
      self.namespace_declaration(
        form,
        token.span.start,
        token.span.end,
        ambient,
      )
    }
  }
}

///|
/// Preserve each dotted name as a source-ordered namespace declaration.
fn Context::namespace_declaration(
  self : Context,
  form : @ast.NamespaceForm,
  start : Int32,
  anchor : Int32,
  ambient : Bool,
) -> Parsed raise {
  self.enter()
  let before = self.diagnostics.length()
  let token = self.current
  let quoted = form == ModuleKeyword && token.kind == StringLiteral
  let (name, name_end) = if quoted {
    if !ambient {
      self.error(UnexpectedToken, token.span)
    }
    let id = self.literal(token)
    self.advance()
    (id, token.span.end)
  } else {
    self.enum_namespace_name(
      anchor,
      segment=form is (DottedSegment | GlobalAugmentation),
    )
  }
  let mut end = name_end
  let body = if !quoted &&
    form != GlobalAugmentation &&
    self.current.kind == Dot {
    let dot = self.current.span
    self.advance()
    let child = self.namespace_declaration(
      DottedSegment,
      self.current.span.start,
      dot.end,
      ambient,
    )
    end = child.end
    Some(child.id)
  } else if self.current.kind == LeftBrace {
    let child = self.namespace_body(ambient, quoted)
    end = child.end
    Some(child.id)
  } else {
    if quoted {
      end = self.semicolon(end)
    } else {
      ignore(self.expect(LeftBrace, "'{'"))
    }
    None
  }
  let flags = if self.diagnostics.length() != before {
    @ast.RECOVERED
  } else {
    0U
  }
  let id = self.builder.namespace_declaration(
    form,
    name,
    body,
    { start: start.min(end), end, },
    flags~,
  )
  self.leave()
  { id, start: start.min(end), end, facts: 0U, }
}

///|
/// Give namespace bodies their own function and statement-list permissions.
fn Context::namespace_body(
  self : Context,
  ambient : Bool,
  external_module : Bool,
) -> Parsed raise {
  let before = self.diagnostics.length()
  let frame = self.save_frame()
  let token = self.current
  self.functions = 0
  self.new_target = false
  self.super_property = false
  self.super_call = false
  self.await_context = false
  self.yield_context = false
  self.in_parameters = false
  self.class_initializer = None
  self.loops = 0
  self.switches = 0
  self.label_base = self.labels.length()
  self.in_namespace = true
  errdefer self.restore_frame(frame)
  self.advance()
  let items = self.statement_list(
    in_block=true,
    token.span.end,
    modules=true,
    declaration_file=ambient,
    namespace_body=true,
    namespace_imports=external_module,
  )
  let close = self.current.span
  let end = if self.expect(RightBrace, "'}'") { close.end } else { close.start }
  self.restore_frame(frame)
  let flags = if self.diagnostics.length() != before {
    @ast.RECOVERED
  } else {
    0U
  }
  let id = self.builder.namespace_body(
    items.body,
    { start: token.span.start, end, },
    flags~,
  )
  { id, start: token.span.start, end, facts: 0U, }
}
