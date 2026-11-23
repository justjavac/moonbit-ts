///|
/// Field keys add private names to the ordinary object-key grammar.
fn class_key_start(kind : @lexer.TokenKind) -> Bool {
  object_key_start(kind) || kind == PrivateIdentifier
}

///|
/// Read a field with caller-parameterized keys and an isolated initializer.
fn Context::class_field(self : Context) -> @ast.NodeId raise {
  let token = self.current
  let diagnostic_base = self.diagnostics.length()
  let mut is_static = false
  if token.kind == KwStatic && (token.flags & @lexer.HAS_ESCAPE) == 0U {
    self.charge(1)
    let next = self.scanner.peek()
    if next.kind == LeftBrace {
      return self.unsupported_class_member(token)
    }
    if class_key_start(next.kind) || next.kind == Star {
      is_static = true
      self.advance()
    }
  }
  let key_token = self.current
  if key_token.kind is (KwAsync | KwGet | KwSet | KwAccessor) &&
    (key_token.flags & @lexer.HAS_ESCAPE) == 0U {
    self.charge(1)
    let next = self.scanner.peek()
    let same_line = key_token.kind is (KwGet | KwSet) || !next.newline_before()
    if same_line && (class_key_start(next.kind) || next.kind == Star) {
      return self.unsupported_class_member(token)
    }
  }
  if !class_key_start(key_token.kind) {
    return self.unsupported_class_member(token)
  }
  let computed = key_token.kind == LeftBracket
  let mut end = key_token.span.end
  let key : Parsed = if computed {
    self.advance()
    let key = self.expression(2, allow_in=true)
    end = key.end
    if self.current.kind == RightBracket {
      end = self.current.span.end
      self.advance()
    } else {
      ignore(self.expect(RightBracket, "']'"))
    }
    key
  } else if key_token.kind is (StringLiteral | NumericLiteral | BigIntLiteral) {
    let id = self.literal(key_token)
    self.advance()
    { id, start: key_token.span.start, end: key_token.span.end, facts: 0U, }
  } else {
    self.property_name()
  }
  if self.current.kind == LeftParen {
    return self.unsupported_class_member(token, initial_end=Some(end))
  }
  if !computed {
    let name = self.class_field_name(key_token)
    if name == 1 ||
      (name == 2 && is_static && key_token.kind != PrivateIdentifier) {
      self.error(InvalidClassField, key_token.span)
    }
  }
  let value = if self.current.kind == Equals {
    self.advance()
    let value = self.class_field_initializer()
    end = value.end
    Some(value.id)
  } else {
    None
  }
  if self.current.kind is (Semicolon | RightBrace | Eof) ||
    self.current.newline_before() {
    end = self.semicolon(end)
  } else {
    ignore(self.expect(Semicolon, "';' after a class field"))
    end = self.class_field_tail(end)
    end = self.semicolon(end)
  }
  self.builder.property_definition(
    key.id,
    value,
    { start: token.span.start, end, },
    computed~,
    is_static~,
    flags=if self.diagnostics.length() > diagnostic_base {
      @ast.RECOVERED
    } else {
      0U
    },
  )
}

///|
/// ClassField Initializer resets suspension and parameters but has HomeObject.
fn Context::class_field_initializer(self : Context) -> Parsed raise {
  let frame = self.save_frame()
  let depth_base = self.depth
  let scratch = self.scratch.length()
  let quasis = self.quasi_scratch.length()
  let labels = self.labels.length()
  let parameters = self.parameter_scratch.length()
  let slots = self.parameter_slots.length()
  self.functions = 0
  self.await_context = false
  self.yield_context = false
  self.in_parameters = false
  self.field_initializer = true
  self.strict = true
  self.new_target = true
  self.super_property = true
  self.super_call = false
  self.loops = 0
  self.switches = 0
  self.label_base = labels
  errdefer {
    self.restore_frame(frame)
    self.depth = depth_base
    self.scratch.truncate(scratch)
    self.quasi_scratch.truncate(quasis)
    self.labels.truncate(labels)
    self.parameter_scratch.truncate(parameters)
    self.parameter_slots.truncate(slots)
  }
  let value = self.expression(2, allow_in=true)
  self.restore_frame(frame)
  self.scratch.truncate(scratch)
  self.quasi_scratch.truncate(quasis)
  self.labels.truncate(labels)
  self.parameter_scratch.truncate(parameters)
  self.parameter_slots.truncate(slots)
  value
}

///|
/// Decode only escaped name candidates; ordinary keys keep source-backed bytes.
fn Context::class_field_name(
  self : Context,
  token : @lexer.Token,
) -> Int32 raise {
  let raw = self.scanner.source().slice(token.span).unwrap()
  if token.kind.is_identifier_name() || token.kind == PrivateIdentifier {
    let text = if (token.flags & @lexer.HAS_ESCAPE) != 0U {
      self.charge(raw.length())
      token.identifier_text(self.scanner.source()) catch {
        _ => return 0
      }
    } else if token.kind == PrivateIdentifier {
      raw[1:]
    } else {
      raw
    }
    if text == b"constructor" {
      1
    } else if text == b"prototype" {
      2
    } else {
      0
    }
  } else if token.kind == StringLiteral {
    if raw.length() >= 2 && (token.flags & @lexer.HAS_ESCAPE) == 0U {
      let text = raw[1:raw.length() - 1]
      return if text == b"constructor" {
        1
      } else if text == b"prototype" {
        2
      } else {
        0
      }
    }
    self.charge(raw.length())
    let units = token.string_text(self.scanner.source()).units() catch {
        _ => return 0
      }
    let expected : BytesView = if units.length() == 11 {
      b"constructor"
    } else if units.length() == 9 {
      b"prototype"
    } else {
      return 0
    }
    for index in 0..<units.length() {
      if units[index].to_uint() != expected[index].to_uint() {
        return 0
      }
    }
    if units.length() == 11 {
      1
    } else {
      2
    }
  } else {
    0
  }
}

///|
/// Synchronize a malformed field tail without treating comma as a member separator.
fn Context::class_field_tail(
  self : Context,
  initial_end : Int32,
) -> Int32 raise {
  let mut depth = 0
  let mut end = initial_end
  for ;; {
    let token = self.current
    if token.kind == Eof ||
      (
        depth == 0 &&
        (token.kind is (Semicolon | RightBrace) || token.newline_before())
      ) {
      break
    }
    if token.kind is (TemplateHead | NoSubstitutionTemplate) {
      end = self.template_literal(false).end
      continue
    }
    if token.kind is (LeftParen | LeftBracket | LeftBrace) {
      if depth >= self.max_depth - self.depth {
        raise ParseStop::WorkLimit
      }
      depth += 1
    } else if token.kind is (RightParen | RightBracket | RightBrace) &&
      depth > 0 {
      depth -= 1
    }
    end = token.span.end
    self.advance()
  }
  end
}
