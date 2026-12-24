///|
/// A completed formal list, kept inline rather than a heap grammar object.
#valtype
priv struct FormalParameters {
  nodes : @ast.IndexRange
  simple : Bool
  end : Int32
}

///|
/// Formal-parameter metadata stays in the existing sixteen-byte Parsed value.
const FACT_PARAMETER_REST : UInt32 = 8388608U

///|
const FACT_PARAMETER_NON_SIMPLE : UInt32 = 16777216U

///|
/// Parse one default, pattern or final rest using the shared binding grammar.
fn Context::formal_parameter(self : Context, typed : Bool) -> Parsed raise {
  let token = self.current
  if typed && token.kind == KwThis {
    self.advance()
    let binding = self.builder.identifier(token.span, role=Name)
    let annotation = self.optional_type_annotation()
    let mut flags = @ast.THIS_PARAMETER
    let end = if annotation is Some(annotation) {
      flags = flags | (self.builder.flags(annotation) & @ast.RECOVERED)
      self.builder.span(annotation).end
    } else {
      token.span.end
    }
    let start = token.span.start
    let id = self.builder.typed_parameter(
      binding,
      annotation,
      None,
      { start, end, },
      flags~,
    )
    return { id, start, end, facts: 0U, }
  }
  let rest = token.kind == Ellipsis
  if rest {
    self.advance()
  }
  let binding = if typed {
    let target = self.binding_pattern()
    if self.current.kind is (Colon | QuestionMark) {
      return self.typed_parameter(token, target, rest)
    }
    self.binding_default(target)
  } else {
    self.binding_element()
  }
  if !rest {
    return {
      ..binding,
      facts: if self.builder.kind(binding.id) == Identifier {
        0U
      } else {
        FACT_PARAMETER_NON_SIMPLE
      },
    }
  }
  let has_default = self.builder.data(binding.id) is AssignmentPattern(_, _)
  let span : @source.Span = { start: token.span.start, end: binding.end, }
  if has_default {
    self.diagnostics.push(
      @diagnostics.Diagnostic(InvalidParameter, span, parameters=[
        Text("rest cannot have an initializer"),
      ]),
    )
  }
  let id = self.builder.rest_element(binding.id, span)
  if has_default {
    self.builder.recover_node(id)
  }
  {
    id,
    start: span.start,
    end: span.end,
    facts: FACT_PARAMETER_REST | FACT_PARAMETER_NON_SIMPLE,
  }
}

///|
/// Store source-ordered parameters and retain only their actual BoundNames.
fn Context::formal_parameters(
  self : Context,
  typed~ : Bool = false,
  parameter_properties~ : Bool = false,
) -> FormalParameters raise {
  let base = self.scratch.length()
  let mut end = self.current.span.start
  if !self.expect(LeftParen, "'('") {
    return { nodes: self.list(base), simple: true, end, }
  }
  let mut simple = true
  for ;; {
    if self.current.kind is (RightParen | Eof) {
      break
    }
    let first = self.current
    let modifiers = if typed && parameter_properties {
      self.parameter_property_modifiers()
    } else {
      0U
    }
    let name_token = self.current
    let parameter = self.formal_parameter(typed)
    end = parameter.end
    simple = simple && (parameter.facts & FACT_PARAMETER_NON_SIMPLE) == 0U
    let direct_name = (parameter.facts & FACT_PARAMETER_REST) == 0U &&
      (
        (parameter.facts & FACT_PARAMETER_NON_SIMPLE) == 0U ||
        (
          name_token.kind.is_identifier_name() &&
          self.builder.data(parameter.id) is AssignmentPattern(target, _) &&
          self.builder.kind(target) == Identifier
        )
      )
    if typed && name_token.kind == KwThis {
      // The erased receiver is not a runtime binding.
      ()
    } else if direct_name {
      self.charge(1)
      self.scratch_push(self.parameter_scratch, name_token)
    } else {
      self.collect_parameter_names(parameter.id)
    }
    let id = if modifiers != 0U {
      let span : @source.Span = { start: first.span.start, end: parameter.end, }
      let invalid = (parameter.facts & FACT_PARAMETER_REST) != 0U ||
        !self.parameter_property_binding(parameter.id)
      if invalid {
        self.diagnostics.push(
          @diagnostics.Diagnostic(InvalidParameter, span, parameters=[
            Text("a parameter property requires a named binding"),
          ]),
        )
      }
      self.builder.parameter_property(
        parameter.id,
        span,
        flags=modifiers | (if invalid { @ast.RECOVERED } else { 0U }),
      )
    } else {
      parameter.id
    }
    self.scratch_push(self.scratch, id)
    if self.current.kind != Comma {
      break
    }
    if (parameter.facts & FACT_PARAMETER_REST) != 0U {
      self.diagnostics.push(
        @diagnostics.Diagnostic(InvalidParameter, self.current.span, parameters=[
          Text("rest must be last without a trailing comma"),
        ]),
      )
      self.builder.recover_node(parameter.id)
    }
    end = self.current.span.end
    self.advance()
  }
  let nodes = self.list(base)
  let close = self.current.span
  if self.expect(RightParen, "')'") {
    end = close.end
  }
  { nodes, simple, end, }
}

///|
/// Recognize an unescaped async prefix with no intervening line terminator.
fn Context::async_function_prefix(self : Context) -> Bool raise ParseStop {
  if self.current.kind != KwAsync ||
    (self.current.flags & @lexer.HAS_ESCAPE) != 0U {
    return false
  }
  self.charge(1)
  let next = self.lookahead()
  next.kind == KwFunction &&
  !next.newline_before() &&
  (next.flags & @lexer.HAS_ESCAPE) == 0U
}

///|
/// Parse function forms with distinct declaration/expression-name and body frames.
fn Context::function(
  self : Context,
  declaration~ : Bool = true,
  is_async~ : Bool = false,
  default_export~ : Bool = false,
  ambient~ : Bool = false,
  allow_signature~ : Bool = true,
) -> Parsed raise {
  self.enter()
  let token = self.current
  let diagnostic_base = self.diagnostics.length()
  let frame = self.save_frame()
  let label_length = self.labels.length()
  let parameter_base = self.parameter_scratch.length()
  let scratch_base = self.scratch.length()
  let quasi_base = self.quasi_scratch.length()
  if is_async {
    self.advance()
  }
  ignore(self.expect(KwFunction, "'function'"))
  let is_generator = self.current.kind == Star
  if is_generator {
    self.advance()
  }
  if !declaration {
    self.await_context = is_async
    self.yield_context = is_generator
  }
  let name_token = self.current
  let name = if name_token.kind.is_identifier_name() {
    Some(self.binding_pattern().id)
  } else {
    if declaration && !default_export {
      self.error(InvalidBindingIdentifier, self.current.span)
    }
    None
  }
  self.functions = frame.functions + 1
  self.class_initializer = None
  self.new_target = true
  self.super_property = false
  self.super_call = false
  self.await_context = is_async
  self.yield_context = is_generator
  self.in_parameters = true
  self.loops = 0
  self.switches = 0
  self.label_base = label_length
  let typed = self.lang.is_typescript()
  let type_parameters = if typed { self.type_parameters() } else { None }
  let parameters = self.formal_parameters(typed~)
  self.in_parameters = false
  let return_type = if typed { self.optional_return_type() } else { None }
  let flags = (if is_async { @ast.ASYNC } else { 0U }) |
    (if is_generator { @ast.GENERATOR } else { 0U })
  if typed &&
    declaration &&
    allow_signature &&
    self.current.kind != LeftBrace &&
    (
      ambient ||
      self.current.kind is (Semicolon | Eof | RightBrace) ||
      self.current.newline_before()
    ) {
    let end = self.semicolon(
      match return_type {
        Some(annotation) => self.builder.span(annotation).end
        None => parameters.end
      },
    )
    self.validate_parameter_names(parameter_base, duplicates=true)
    self.validate_signature_parameters(parameters.nodes)
    if is_generator {
      self.error(UnexpectedToken, token.span)
    }
    self.parameter_scratch.truncate(parameter_base)
    self.restore_frame(frame)
    self.labels.truncate(label_length)
    self.scratch.truncate(scratch_base)
    self.quasi_scratch.truncate(quasi_base)
    let span : @source.Span = { start: token.span.start, end, }
    let flags = flags |
      (if self.diagnostics.length() != diagnostic_base {
        @ast.RECOVERED
      } else {
        0U
      })
    let id = self.builder.function_signature(
      name,
      parameters.nodes,
      span,
      type_parameters?,
      return_type?,
      flags~,
    )
    self.leave()
    return { id, start: span.start, end, facts: 0U, }
  }
  if ambient {
    self.error(UnexpectedToken, self.current.span)
  }
  let body = self.function_body()
  if self.strict && name is Some(name) && self.builder.kind(name) == Identifier {
    self.strict_binding_name(name_token)
  }
  self.validate_formals(parameters, parameter_base, body.id, unique=false)
  self.parameter_scratch.truncate(parameter_base)
  self.restore_frame(frame)
  self.labels.truncate(label_length)
  self.scratch.truncate(scratch_base)
  self.quasi_scratch.truncate(quasi_base)
  let span : @source.Span = { start: token.span.start, end: body.end, }
  let flags = if ambient { flags | @ast.RECOVERED } else { flags }
  let id = if declaration {
    self.builder.function_declaration(
      name,
      parameters.nodes,
      body.id,
      span,
      type_parameters?,
      return_type?,
      flags~,
    )
  } else {
    self.builder.function_expression(
      name,
      parameters.nodes,
      body.id,
      span,
      type_parameters?,
      return_type?,
      flags~,
    )
  }
  self.leave()
  { id, start: span.start, end: span.end, facts: 0U, }
}

///|
/// Require a function block while leaving a missing body's caller token intact.
fn Context::function_body(self : Context) -> Parsed raise {
  if self.current.kind == LeftBrace {
    self.block(directives=true)
  } else {
    self.error(UnexpectedToken, self.current.span)
    let span : @source.Span = {
      start: self.current.span.start,
      end: self.current.span.start,
    }
    {
      id: self.builder.block(self.builder.list([]), span, flags=@ast.RECOVERED),
      start: span.start,
      end: span.end,
      facts: 0U,
    }
  }
}

///|
/// Validate simple/non-simple and unique headers after body directives are known.
fn Context::validate_formals(
  self : Context,
  parameters : FormalParameters,
  parameter_base : Int32,
  body : @ast.NodeId,
  unique~ : Bool,
) -> Unit raise {
  if !parameters.simple && self.function_strict_directive(body) is Some(span) {
    self.error(StrictNonSimpleParameters, span)
  }
  self.validate_parameter_names(
    parameter_base,
    duplicates=unique || self.strict || !parameters.simple,
  )
}

///|
/// Detect only an actual direct use-strict directive, including inherited strict.
fn Context::function_strict_directive(
  self : Context,
  body : @ast.NodeId,
) -> @source.Span? raise {
  guard self.builder.data(body) is Block(items) else { return None }
  for index in 0..<items.length() {
    self.charge(1)
    let item = self.builder.list_at(items, index)
    let flags = self.builder.flags(item)
    if (flags & @ast.DIRECTIVE) == 0U {
      break
    }
    if (flags & @ast.USE_STRICT_DIRECTIVE) != 0U &&
      self.builder.data(item) is ExpressionStatement(expression) {
      return Some(self.builder.span(expression))
    }
  }
  None
}
