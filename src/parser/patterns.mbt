///|
/// Validate canonical target names without copying ordinary identifier bytes.
fn Context::pattern_identifier(
  self : Context,
  id : @ast.NodeId,
  binding : Bool,
  lexical : Bool,
) -> Unit raise {
  if !self.strict && (!binding || !lexical) {
    if binding {
      self.builder.set_identifier_role(id, Binding)
    }
    return
  }
  let span = self.builder.span(id)
  let source = self.scanner.source()
  let raw = source.slice(span).unwrap()
  self.charge(raw.length())
  let mut escaped = false
  for index in 0..<raw.length() {
    if raw[index] == b'\\' {
      escaped = true
      break
    }
  }
  let name = if escaped {
    self.charge(raw.length())
    let token : @lexer.Token = {
      kind: Identifier,
      flags: @lexer.HAS_ESCAPE,
      span,
    }
    token.identifier_text(source) catch {
      _ => {
        self.pattern_error(id, binding, "invalid identifier escape")
        return
      }
    }
  } else {
    raw
  }
  if (self.strict && (name == b"eval" || name == b"arguments")) ||
    (binding && lexical && name == b"let") {
    self.pattern_error(id, binding, "restricted target name")
  } else if binding {
    self.builder.set_identifier_role(id, Binding)
  }
}

///|
/// Reclassify only target fields of a source-local cover, before publication.
fn Context::to_pattern(
  self : Context,
  id : @ast.NodeId,
  binding~ : Bool,
  lexical~ : Bool = false,
  allow_default~ : Bool = true,
) -> Unit raise {
  self.enter()
  self.charge(1)
  let data = self.builder.data(id)
  let grouped = self.group_index(id) >= 0 || data is ParenthesizedExpression(_)
  if grouped && (binding || !self.simple_pattern_target(id)) {
    self.pattern_error(id, binding, "parenthesized pattern target")
    self.leave()
    return
  }
  match data {
    Identifier(_) => self.pattern_identifier(id, binding, lexical)
    MemberExpression(_, _, _, optional) =>
      if binding || optional {
        self.pattern_error(id, binding, "member or optional binding target")
      }
    ParenthesizedExpression(inner) =>
      self.to_pattern(inner, binding=false, lexical~, allow_default=false)
    ArrayExpression(elements) | ArrayPattern(elements) => {
      for index in 0..<elements.length() {
        let child = self.builder.list_at(elements, index)
        let rest = self.builder.data(child)
          is (SpreadElement(_) | RestElement(_))
        if rest &&
          (index + 1 != elements.length() || self.rest_has_comma(child)) {
          self.pattern_error(
            child, binding, "rest must be last without a trailing comma",
          )
        } else if self.builder.kind(child) != ArrayHole {
          self.to_pattern(child, binding~, lexical~)
        }
      }
      self.builder.reinterpret_pattern(id)
    }
    ObjectExpression(properties) | ObjectPattern(properties) => {
      for index in 0..<properties.length() {
        let child = self.builder.list_at(properties, index)
        match self.builder.data(child) {
          SpreadElement(argument) | RestElement(argument) =>
            if index + 1 != properties.length() || self.rest_has_comma(child) {
              self.pattern_error(
                child, binding, "object rest must be last without a trailing comma",
              )
            } else if (binding && self.builder.kind(argument) != Identifier) ||
              (!binding && !self.simple_pattern_target(argument)) {
              self.pattern_error(child, binding, "invalid object rest target")
            } else {
              self.to_pattern(child, binding~, lexical~)
            }
          ObjectProperty(_, value, form, is_method, _, _) =>
            if form != Init || is_method {
              self.pattern_error(
                child, binding, "methods and accessors are not pattern properties",
              )
            } else {
              self.to_pattern(value, binding~, lexical~)
              self.builder.reinterpret_pattern(child)
            }
          PatternProperty(_, value, _, _) =>
            self.to_pattern(value, binding~, lexical~)
          ErrorNode => ()
          _ => self.pattern_error(child, binding, "invalid pattern property")
        }
      }
      self.builder.reinterpret_pattern(id)
    }
    AssignmentExpression(left, _, operator) =>
      if operator != Assign || !allow_default {
        self.pattern_error(id, binding, "only plain '=' defaults are allowed")
      } else {
        self.to_pattern(left, binding~, lexical~, allow_default=false)
        self.builder.reinterpret_pattern(id)
      }
    AssignmentPattern(left, _) =>
      if !allow_default {
        self.pattern_error(id, binding, "rest or target cannot have a default")
      } else {
        self.to_pattern(left, binding~, lexical~, allow_default=false)
      }
    SpreadElement(argument) | RestElement(argument) =>
      if self.builder.data(argument)
        is (AssignmentExpression(_, _, _) | AssignmentPattern(_, _)) {
        self.pattern_error(id, binding, "rest cannot have an initializer")
      } else {
        self.to_pattern(argument, binding~, lexical~, allow_default=false)
        self.builder.reinterpret_pattern(id)
      }
    ErrorNode =>
      if binding {
        self.error(InvalidBindingIdentifier, self.builder.span(id))
      }
    _ => self.pattern_error(id, binding, "invalid destructuring target")
  }
  self.leave()
}

///|
/// Parse a binding target, preserving expression islands in nested defaults.
fn Context::binding_pattern(
  self : Context,
  lexical~ : Bool = false,
) -> Parsed raise {
  let token = self.current
  if token.kind is (LeftBracket | LeftBrace) {
    let cover = if token.kind == LeftBracket {
      self.array_expression()
    } else {
      self.object_expression()
    }
    self.to_pattern(cover.id, binding=true, lexical~)
    return cover
  }
  if self.identifier_allowed(token) {
    let id = self.builder.identifier(token.span, role=Binding)
    self.advance()
    self.pattern_identifier(id, true, lexical)
    return {
      id,
      start: token.span.start,
      end: token.span.end,
      facts: FACT_IDENTIFIER,
    }
  }
  self.error(InvalidBindingIdentifier, token.span)
  let sync = token.kind
    is (Eof
    | Equals
    | Comma
    | Semicolon
    | RightBracket
    | RightBrace
    | RightParen)
  if !sync {
    self.advance()
  }
  let span : @source.Span = {
    start: token.span.start,
    end: if sync {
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
/// Parse one formal binding element with an ordinary +In default initializer.
fn Context::binding_element(self : Context) -> Parsed raise {
  let target = self.binding_pattern()
  self.binding_default(target)
}

///|
fn Context::binding_default(self : Context, target : Parsed) -> Parsed raise {
  if self.current.kind != Equals {
    return target
  }
  self.advance()
  let value = self.expression(2)
  let span : @source.Span = { start: target.start, end: value.end, }
  {
    id: self.builder.assignment_pattern(target.id, value.id, span),
    start: span.start,
    end: span.end,
    facts: 0U,
  }
}
