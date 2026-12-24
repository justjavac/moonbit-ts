///|
/// Parse a strict class while retaining caller heritage grammar permissions.
fn Context::class_definition(
  self : Context,
  declaration~ : Bool,
  default_export~ : Bool = false,
  ambient~ : Bool = false,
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
  let value = self.class_contents(declaration~, default_export~, ambient~)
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
fn Context::class_contents(
  self : Context,
  declaration~ : Bool,
  default_export~ : Bool,
  ambient~ : Bool,
) -> Parsed raise {
  let before = self.diagnostics.length()
  let token = self.current
  let abstract_class = token.kind == KwAbstract
  if abstract_class {
    self.advance()
  }
  ignore(self.expect(KwClass, "'class'"))
  let name_token = self.current
  let name = if name_token.kind.is_identifier_name() &&
    name_token.kind != KwExtends &&
    !(self.lang.is_typescript() && name_token.kind == KwImplements) {
    Some(self.binding_pattern().id)
  } else {
    if declaration && !default_export {
      self.error(InvalidBindingIdentifier, name_token.span)
    }
    None
  }
  let type_parameters = if self.lang.is_typescript() {
    self.type_parameters()
  } else {
    None
  }
  let mut super_class : @ast.NodeId? = None
  if self.current.kind == KwExtends {
    if (self.current.flags & @lexer.HAS_ESCAPE) != 0U {
      self.error(UnexpectedToken, self.current.span)
    }
    self.advance()
    let heritage = if self.lang.is_typescript() {
      self.suffix_with_types(self.member_primary(), true, class_heritage=true).0
    } else {
      self.left_hand_side()
    }
    if (heritage.facts & FACT_PRIVATE_NAME) != 0U {
      self.error(InvalidPrivateName, {
        start: heritage.start,
        end: heritage.end,
      })
    }
    super_class = Some(heritage.id)
  }
  let interfaces = if self.lang.is_typescript() &&
    self.current.kind == KwImplements {
    Some(
      self.type_heritage(KwImplements, "'implements'", self.current.span.start).0,
    )
  } else {
    None
  }
  let body = self.class_body(
    derived=super_class is Some(_),
    abstract_class~,
    ambient~,
  )
  let span : @source.Span = { start: token.span.start, end: body.end, }
  let id = if abstract_class ||
    type_parameters is Some(_) ||
    interfaces is Some(_) {
    let empty = @ast.IndexRange::checked(0, 0, 0).unwrap()
    let flags = (if abstract_class { @ast.ABSTRACT_CLASS } else { 0U }) |
      (if self.diagnostics.length() != before { @ast.RECOVERED } else { 0U })
    self.builder.typed_class(
      name,
      type_parameters.unwrap_or(empty),
      super_class,
      interfaces.unwrap_or(empty),
      body.id,
      span,
      declaration~,
      flags~,
    )
  } else if declaration {
    self.builder.class_declaration(name, super_class, body.id, span)
  } else {
    self.builder.class_expression(name, super_class, body.id, span)
  }
  { id, start: span.start, end: span.end, facts: 0U, }
}

///|
fn Context::starts_abstract_class(self : Context) -> Bool raise ParseStop {
  if !self.lang.is_typescript() ||
    self.current.kind != KwAbstract ||
    (self.current.flags & @lexer.HAS_ESCAPE) != 0U {
    return false
  }
  self.charge(1)
  let next = self.lookahead()
  next.kind == KwClass &&
  !next.newline_before() &&
  (next.flags & @lexer.HAS_ESCAPE) == 0U
}

///|
/// Keep fields and methods in source order with a class-local constructor bit.
fn Context::class_body(
  self : Context,
  derived~ : Bool,
  abstract_class~ : Bool = false,
  ambient~ : Bool = false,
) -> Parsed raise {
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
  let mut constructor_seen = false
  let mut private_count = 0
  let mut overload : @ast.NodeId? = None
  for ;; {
    match self.current.kind {
      Eof | RightBrace => break
      Semicolon => self.advance()
      _ => {
        let before = self.current.span.start
        let element = self.class_member(derived~, abstract_class~, ambient~)
        let data = self.builder.data(element)
        match data {
          PropertyDefinition(key, _, false, _)
          | TypedPropertyDefinition(key, _, _, false, _)
          | MethodDefinition(key, _, _, false, _) =>
            if self.builder.kind(key) == PrivateIdentifier {
              private_count += 1
            }
          _ => ()
        }
        if data is TypedMethodDefinition(key, fn_id, _, false, _) &&
          self.builder.kind(fn_id) == FunctionExpression &&
          self.builder.kind(key) == PrivateIdentifier {
          private_count += 1
        }
        if data
          is (MethodDefinition(key, fn_id, Constructor, _, _)
          | TypedMethodDefinition(key, fn_id, Constructor, _, _)) &&
          self.builder.kind(fn_id) == FunctionExpression {
          if constructor_seen {
            self.error(DuplicateConstructor, self.builder.span(key))
            self.builder.recover_node(element)
          }
          constructor_seen = true
        }
        if self.lang.is_typescript() && !ambient {
          overload = self.class_overload_item(overload, element, data)
        }
        self.scratch_push(self.scratch, element)
        if (self.builder.flags(element) & @ast.RECOVERED) != 0U {
          flags = @ast.RECOVERED
        }
        if self.current.span.start == before && self.current.kind != Eof {
          self.error(UnexpectedToken, self.current.span)
          self.advance()
        }
      }
    }
  }
  if overload is Some(previous) {
    self.missing_method_body(previous)
    flags = @ast.RECOVERED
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
  if self.validate_class_private(members, private_count) {
    flags = @ast.RECOVERED
  }
  let id = self.builder.class_body(members, span, flags~)
  self.leave()
  { id, start: span.start, end: span.end, facts: 0U, }
}

///|
/// Bound unsupported member recovery and leave the outer class brace untouched.
fn Context::unsupported_class_member(
  self : Context,
  token : @lexer.Token,
  initial_end~ : Int32? = None,
) -> @ast.NodeId raise {
  self.error(UnsupportedSyntax, token.span)
  self.recover_class_member(token, initial_end~)
}

///|
/// Recover a malformed member without introducing an unrelated diagnostic.
fn Context::recover_class_member(
  self : Context,
  token : @lexer.Token,
  initial_end~ : Int32? = None,
) -> @ast.NodeId raise {
  let mut braces = 0
  let mut parens = 0
  let mut brackets = 0
  let control_parens : Array[Bool] = []
  let mut previous = token.kind
  let mut regexp_allowed = true
  let mut end = initial_end.unwrap_or(token.span.start)
  for ;; {
    let current = self.current
    if current.kind == Eof || (current.kind == RightBrace && braces == 0) {
      break
    }
    if current.kind is (TemplateHead | NoSubstitutionTemplate) {
      end = self.template_literal(false).end
      previous = NoSubstitutionTemplate
      regexp_allowed = false
      continue
    }
    if regexp_allowed && current.kind is (Slash | SlashEquals) {
      let literal = self.primary_token()
      if literal.kind == RegExpLiteral {
        end = literal.span.end
        self.advance()
        previous = RegExpLiteral
        regexp_allowed = false
        continue
      }
    }
    if current.kind == LeftBrace {
      if braces + parens + brackets >= self.max_depth - self.depth {
        raise ParseStop::WorkLimit
      }
      braces += 1
    } else if current.kind == RightBrace {
      braces -= 1
    } else if current.kind is (LeftParen | LeftBracket) {
      if braces + parens + brackets >= self.max_depth - self.depth {
        raise ParseStop::WorkLimit
      }
      if current.kind == LeftParen {
        control_parens.push(
          previous is (KwIf | KwWhile | KwFor | KwWith | KwSwitch | KwCatch),
        )
        parens += 1
      } else {
        brackets += 1
      }
    } else if current.kind == RightParen && parens > 0 {
      parens -= 1
    } else if current.kind == RightBracket && brackets > 0 {
      brackets -= 1
    }
    regexp_allowed = if current.kind == RightParen {
      control_parens.pop().unwrap_or(false)
    } else {
      !((
        current.kind.is_identifier_name() &&
        (
          (current.kind.properties() & @lexer.CATEGORY_RESERVED) == 0U ||
          previous is (Dot | QuestionDot)
        ) &&
        !(current.kind is (KwAwait | KwYield))
      ) ||
      current.kind
      is (PrivateIdentifier
      | NumericLiteral
      | BigIntLiteral
      | StringLiteral
      | RegExpLiteral
      | KwTrue
      | KwFalse
      | KwNull
      | KwThis
      | KwSuper
      | RightBracket
      | RightBrace
      | PlusPlus
      | MinusMinus))
    }
    end = current.span.end
    previous = current.kind
    self.advance()
    if braces == 0 &&
      parens == 0 &&
      brackets == 0 &&
      current.kind is (Semicolon | RightBrace) {
      break
    }
  }
  self.builder.error_node({ start: token.span.start, end, })
}
