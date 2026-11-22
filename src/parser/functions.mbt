///|
/// A completed formal list, kept inline rather than a heap grammar object.
#valtype
priv struct FormalParameters {
  nodes : @ast.IndexRange
  simple : Bool
}

///|
/// Formal-parameter metadata stays in the existing sixteen-byte Parsed value.
const FACT_PARAMETER_REST : UInt32 = 8388608U

///|
const FACT_PARAMETER_NON_SIMPLE : UInt32 = 16777216U

///|
/// Parse one default, pattern or final rest using the shared binding grammar.
fn Context::formal_parameter(self : Context) -> Parsed raise {
  let token = self.current
  let rest = token.kind == Ellipsis
  if rest {
    self.advance()
  }
  let binding = self.binding_element()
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
fn Context::formal_parameters(self : Context) -> FormalParameters raise {
  let base = self.scratch.length()
  if !self.expect(LeftParen, "'('") {
    return { nodes: self.list(base), simple: true, }
  }
  let mut simple = true
  for ;; {
    if self.current.kind is (RightParen | Eof) {
      break
    }
    let name_token = self.current
    let parameter = self.formal_parameter()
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
    if direct_name {
      self.charge(1)
      self.parameter_scratch.push(name_token)
    } else {
      self.collect_parameter_names(parameter.id)
    }
    self.scratch.push(parameter.id)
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
    self.advance()
  }
  let nodes = self.list(base)
  ignore(self.expect(RightParen, "')'"))
  { nodes, simple, }
}

///|
/// Parse ordinary declarations/expressions with one frame covering the header.
fn Context::function(
  self : Context,
  declaration~ : Bool = true,
) -> Parsed raise {
  self.enter()
  let token = self.current
  let strict_before = self.strict
  let functions = self.functions
  let loops = self.loops
  let switches = self.switches
  let label_base = self.label_base
  let label_length = self.labels.length()
  let parameter_base = self.parameter_scratch.length()
  let scratch_base = self.scratch.length()
  let quasi_base = self.quasi_scratch.length()
  self.advance()
  let name_token = self.current
  let name = if name_token.kind.is_identifier_name() {
    Some(self.binding_pattern().id)
  } else {
    if declaration {
      self.error(InvalidBindingIdentifier, self.current.span)
    }
    None
  }
  self.functions = functions + 1
  self.loops = 0
  self.switches = 0
  self.label_base = label_length
  let parameters = self.formal_parameters()
  let body = if self.current.kind == LeftBrace {
    self.block(directives=true)
  } else {
    self.error(UnexpectedToken, self.current.span)
    let span : @source.Span = {
      start: self.current.span.start,
      end: self.current.span.start,
    }
    Parsed::{
      id: self.builder.block(self.builder.list([]), span, flags=@ast.RECOVERED),
      start: span.start,
      end: span.end,
      facts: 0U,
    }
  }
  if self.strict && name is Some(name) && self.builder.kind(name) == Identifier {
    self.strict_binding_name(name_token)
  }
  if !parameters.simple && self.function_strict_directive(body.id) is Some(span) {
    self.error(StrictNonSimpleParameters, span)
  }
  self.validate_parameter_names(
    parameter_base,
    duplicates=self.strict || !parameters.simple,
  )
  self.parameter_scratch.truncate(parameter_base)
  self.strict = strict_before
  self.functions = functions
  self.loops = loops
  self.switches = switches
  self.label_base = label_base
  self.labels.truncate(label_length)
  self.scratch.truncate(scratch_base)
  self.quasi_scratch.truncate(quasi_base)
  let span : @source.Span = { start: token.span.start, end: body.end, }
  let id = if declaration {
    self.builder.function_declaration(name, parameters.nodes, body.id, span)
  } else {
    self.builder.function_expression(name, parameters.nodes, body.id, span)
  }
  self.leave()
  { id, start: span.start, end: span.end, facts: 0U, }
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
