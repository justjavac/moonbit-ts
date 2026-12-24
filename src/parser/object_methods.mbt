///|
/// Distinguish a key from the ordinary async/get/set method names without a tree.
fn object_key_start(kind : @lexer.TokenKind) -> Bool {
  kind.is_identifier_name() ||
  kind is (LeftBracket | StringLiteral | NumericLiteral | BigIntLiteral)
}

///|
/// Share class/object formals and bodies with an isolated HomeObject frame.
fn Context::method_function(
  self : Context,
  kind : @ast.PropertyKind,
  is_async : Bool,
  is_generator : Bool,
  super_call~ : Bool = false,
  typed~ : Bool = false,
  allow_signature~ : Bool = false,
  parameter_properties~ : Bool = false,
  type_only~ : Bool = false,
) -> Parsed raise {
  let depth_base = self.depth
  self.enter()
  let open = self.current
  let diagnostics = self.diagnostics.length()
  let frame = self.save_frame()
  let labels = self.labels.length()
  let parameters_base = self.parameter_scratch.length()
  let slots_base = self.parameter_slots.length()
  let scratch = self.scratch.length()
  let quasis = self.quasi_scratch.length()
  self.functions = frame.functions + 1
  self.class_initializer = None
  self.new_target = true
  self.super_property = true
  self.super_call = super_call
  self.await_context = is_async
  self.yield_context = is_generator
  self.in_parameters = true
  self.loops = 0
  self.switches = 0
  self.label_base = labels
  errdefer {
    self.restore_frame(frame)
    self.depth = depth_base
    self.labels.truncate(labels)
    self.parameter_scratch.truncate(parameters_base)
    self.parameter_slots.truncate(slots_base)
    self.scratch.truncate(scratch)
    self.quasi_scratch.truncate(quasis)
  }
  let type_parameters = if typed { self.type_parameters() } else { None }
  let parameters = self.formal_parameters(typed~, parameter_properties~)
  let count = parameters.nodes.length()
  let rest = count == 1 &&
    ({
      let first = self.builder.list_at(parameters.nodes, 0)
      self.builder.kind(first) == RestElement ||
      (typed && (self.builder.flags(first) & @ast.PARAMETER_REST) != 0U)
    })
  if (kind == Get && count != 0) || (kind == Set && (count != 1 || rest)) {
    self.diagnostics.push(
      @diagnostics.Diagnostic(
        InvalidAccessorParameters,
        { start: open.span.start, end: self.current.span.start, },
        parameters=[
          Text(
            if kind == Get {
              "getter requires zero parameters"
            } else {
              "setter requires one non-rest parameter"
            },
          ),
        ],
      ),
    )
  }
  self.in_parameters = false
  let return_type = if typed { self.optional_return_type() } else { None }
  if return_type is Some(annotation) && (kind == Set || parameter_properties) {
    self.error(InvalidClassMethod, self.builder.span(annotation))
  }
  let has_signature = allow_signature &&
    self.current.kind != LeftBrace &&
    (
      type_only ||
      self.current.kind is (Semicolon | RightBrace | Eof) ||
      self.current.newline_before()
    )
  let (body, end) : (@ast.NodeId?, Int32) = if has_signature {
    if is_generator {
      self.error(InvalidClassMethod, open.span)
    }
    self.validate_parameter_names(parameters_base, duplicates=true)
    self.validate_signature_parameters(parameters.nodes)
    let end = self.semicolon(
      return_type.map_or(parameters.end, id => self.builder.span(id).end),
    )
    (None, end)
  } else {
    if type_only {
      self.error(InvalidClassMethod, self.current.span)
    }
    let body = self.function_body()
    self.validate_formals(parameters, parameters_base, body.id, unique=true)
    (Some(body.id), body.end)
  }
  self.parameter_scratch.truncate(parameters_base)
  self.parameter_slots.truncate(slots_base)
  self.restore_frame(frame)
  self.labels.truncate(labels)
  self.scratch.truncate(scratch)
  self.quasi_scratch.truncate(quasis)
  let span : @source.Span = { start: open.span.start, end, }
  let flags = (if is_async { @ast.ASYNC } else { 0U }) |
    (if is_generator { @ast.GENERATOR } else { 0U })
  let id = if body is Some(body) {
    self.builder.function_expression(
      None,
      parameters.nodes,
      body,
      span,
      type_parameters?,
      return_type?,
      flags~,
    )
  } else {
    let flags = flags |
      (if self.diagnostics.length() != diagnostics {
        @ast.RECOVERED
      } else {
        0U
      })
    self.builder.function_signature(
      None,
      parameters.nodes,
      span,
      type_parameters?,
      return_type?,
      flags~,
    )
  }
  self.leave()
  { id, start: span.start, end: span.end, facts: 0U, }
}
