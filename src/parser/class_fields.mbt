///|
/// Field keys add private names to the ordinary object-key grammar.
fn class_key_start(kind : @lexer.TokenKind) -> Bool {
  object_key_start(kind) || kind == PrivateIdentifier
}

///|
/// Finish a field after the shared member prefix and key have been consumed.
fn Context::finish_class_field(
  self : Context,
  token : @lexer.Token,
  key_token : @lexer.Token,
  key : Parsed,
  key_end : Int32,
  computed~ : Bool,
  is_static~ : Bool,
  diagnostic_base~ : Int32,
  modifiers~ : UInt32 = 0U,
) -> @ast.NodeId raise {
  let mut end = key_end
  let mut flags = modifiers
  if !computed {
    let name = self.class_field_name(key_token)
    if name == 1 ||
      (name == 2 && is_static && key_token.kind != PrivateIdentifier) {
      self.error(InvalidClassField, key_token.span)
    }
  }
  if self.lang.is_typescript() && !self.current.newline_before() {
    match self.current.kind {
      QuestionMark => flags = flags | @ast.CLASS_OPTIONAL
      LogicalNot => flags = flags | @ast.CLASS_DEFINITE
      _ => ()
    }
    if (flags & (@ast.CLASS_OPTIONAL | @ast.CLASS_DEFINITE)) != 0U {
      end = self.current.span.end
      self.advance()
    }
  }
  let annotation = if self.lang.is_typescript() {
    self.optional_type_annotation()
  } else {
    None
  }
  if annotation is Some(annotation) {
    end = self.builder.span(annotation).end
  }
  let value = if self.current.kind == Equals {
    if (
        flags & (@ast.CLASS_ABSTRACT | @ast.CLASS_DECLARE | @ast.CLASS_DEFINITE)
      ) !=
      0U {
      self.error(InvalidClassField, self.current.span)
    }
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
  if (flags & @ast.CLASS_DEFINITE) != 0U && annotation is None {
    self.error(InvalidClassField, key_token.span)
  }
  if annotation is Some(_) || flags != 0U {
    flags = flags |
      (if computed { @ast.CLASS_COMPUTED } else { 0U }) |
      (if is_static { @ast.CLASS_STATIC } else { 0U }) |
      (if self.diagnostics.length() > diagnostic_base {
        @ast.RECOVERED
      } else {
        0U
      })
    return self.builder.typed_property_definition(
      key.id,
      annotation,
      value,
      { start: token.span.start, end, },
      flags~,
    )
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
  self.class_initializer = Field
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
