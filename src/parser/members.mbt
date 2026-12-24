///|
/// Read IdentifierName/private spelling; reserved and escaped names remain raw.
fn Context::property_name(self : Context) -> Parsed raise {
  let token = self.current
  if token.kind.is_identifier_name() || token.kind == PrivateIdentifier {
    self.advance()
    let private = token.kind == PrivateIdentifier
    {
      id: if private {
        self.builder.private_identifier(token.span)
      } else {
        self.builder.identifier(token.span, role=Name)
      },
      start: token.span.start,
      end: token.span.end,
      facts: if private {
        FACT_PRIVATE_MEMBER
      } else {
        0U
      },
    }
  } else {
    self.diagnostics.push(
      @diagnostics.Diagnostic(ExpectedToken, token.span, parameters=[
        Text("a property name"),
      ]),
    )
    let synchronization = token.kind
      is (Eof
      | Semicolon
      | RightParen
      | RightBracket
      | RightBrace
      | Comma
      | Colon
      | QuestionMark
      | LeftParen
      | LeftBracket
      | Dot
      | QuestionDot
      | TemplateHead
      | NoSubstitutionTemplate) ||
      token.kind.operator() is Some(_) ||
      token.kind.unary_operator() is Some(_) ||
      token.kind.update_operator() is Some(_)
    let span : @source.Span = if synchronization {
      { start: token.span.start, end: token.span.start, }
    } else {
      token.span
    }
    if !synchronization {
      self.advance()
    }
    {
      id: self.builder.error_node(span),
      start: span.start,
      end: span.end,
      facts: FACT_MISSING_PROPERTY,
    }
  }
}

///|
/// Build a static property link, including a checked recovery property child.
fn Context::static_member(
  self : Context,
  object_node : Parsed,
  optional : Bool,
) -> Parsed raise {
  let property = self.property_name()
  if self.builder.kind(object_node.id) == SuperExpression &&
    (property.facts & FACT_PRIVATE_MEMBER) != 0U {
    self.error(InvalidPrivateName, self.builder.span(property.id))
  }
  let flags = if (property.facts & FACT_MISSING_PROPERTY) != 0U {
    @ast.RECOVERED
  } else {
    0U
  }
  let span : @source.Span = { start: object_node.start, end: property.end, }
  {
    id: self.builder.member_access(
      object_node.id,
      property.id,
      span,
      optional~,
      flags~,
    ),
    start: span.start,
    end: span.end,
    facts: FACT_ASSIGNABLE |
    (property.facts & FACT_PRIVATE_MEMBER) |
    (object_node.facts & FACT_NEW_FORBIDDEN),
  }
}

///|
/// Parse a bracket property with caller-owned synchronization on missing ].
fn Context::computed_member(
  self : Context,
  object_node : Parsed,
  optional : Bool,
) -> Parsed raise {
  self.advance()
  let property = self.expression(1)
  let end = if self.current.kind == RightBracket {
    let end = self.current.span.end
    self.advance()
    end
  } else {
    ignore(self.expect(RightBracket, "']'"))
    property.end
  }
  let span : @source.Span = { start: object_node.start, end, }
  {
    id: self.builder.member_access(
      object_node.id,
      property.id,
      span,
      computed=true,
      optional~,
    ),
    start: span.start,
    end,
    facts: FACT_ASSIGNABLE | (object_node.facts & FACT_NEW_FORBIDDEN),
  }
}

///|
/// Consume postfix links; wrap one continuous optional extent at the boundary.
fn Context::suffix_with_types(
  self : Context,
  initial : Parsed,
  calls : Bool,
  class_heritage~ : Bool = false,
) -> (Parsed, ExpressionTypeArguments?) raise {
  let mut value = initial
  let mut chain = false
  for ;; {
    let kind = self.current.kind
    if (value.facts & FACT_PRIVATE_NAME) != 0U &&
      kind
      is (Dot
      | LeftBracket
      | LeftParen
      | QuestionDot
      | TemplateHead
      | NoSubstitutionTemplate) {
      self.error(InvalidPrivateName, { start: value.start, end: value.end, })
    }
    value = match kind {
      Dot => {
        self.advance()
        self.static_member(value, false)
      }
      LeftBracket => self.computed_member(value, false)
      LeftParen if calls => self.call_link(value, false)
      LogicalNot if self.lang.is_typescript() && !self.current.newline_before() => {
        if (value.facts & FACT_PRIVATE_NAME) != 0U {
          self.error(InvalidPrivateName, { start: value.start, end: value.end, })
        }
        self.non_null_assertion(value)
      }
      QuestionDot if calls => {
        self.advance()
        chain = true
        match self.current.kind {
          LeftParen => self.call_link(value, true)
          LeftBracket => self.computed_member(value, true)
          LessThan | ShiftLeft if self.lang.is_typescript() &&
            self.try_expression_type_arguments() is Some(types) =>
            self.call_link(value, true, types~)
          _ => {
            if !self.current.kind.is_identifier_name() &&
              self.current.kind != PrivateIdentifier {
              self.error(InvalidOptionalChain, self.current.span)
            }
            self.static_member(value, true)
          }
        }
      }
      TemplateHead | NoSubstitutionTemplate => {
        if chain && kind is (TemplateHead | NoSubstitutionTemplate) {
          self.error(InvalidOptionalChain, self.current.span)
        }
        self.tagged_template(value)
      }
      LessThan | ShiftLeft if self.lang.is_typescript() &&
        !(self.lang == Tsx && self.jsx_close_prefix()) &&
        self.try_expression_type_arguments(class_heritage~) is Some(types) => {
        if (value.facts & FACT_PRIVATE_NAME) != 0U {
          self.error(InvalidPrivateName, { start: value.start, end: value.end, })
        }
        match self.current.kind {
          LeftParen if calls => self.call_link(value, false, types~)
          TemplateHead | NoSubstitutionTemplate => {
            if chain {
              self.error(InvalidOptionalChain, self.current.span)
            }
            self.tagged_template(value, types~)
          }
          Dot | LeftBracket | LogicalNot => self.instantiate(value, types)
          _ if !calls => return (value, Some(types))
          _ => self.instantiate(value, types)
        }
      }
      _ => break
    }
  }
  if chain {
    let span : @source.Span = { start: value.start, end: value.end, }
    (
      {
        id: self.builder.chain(value.id, span),
        start: span.start,
        end: span.end,
        facts: FACT_CHAIN | (value.facts & FACT_PRIVATE_MEMBER),
      },
      None,
    )
  } else {
    (value, None)
  }
}

///|
/// Read the first term of a member sequence.
fn Context::member_primary(self : Context) -> Parsed raise {
  match self.current.kind {
    KwNew if (self.current.flags & @lexer.HAS_ESCAPE) == 0U =>
      self.new_expression()
    KwImport => self.import_expression()
    _ => self.primary()
  }
}

///|
fn Context::suffix(self : Context, initial : Parsed) -> Parsed raise {
  let (value, _) = self.suffix_with_types(initial, true)
  value
}

///|
/// Complete the LeftHandSideExpression before unary/update/infix productions.
fn Context::left_hand_side(self : Context) -> Parsed raise {
  self.suffix(self.member_primary())
}
