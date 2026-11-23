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
) -> Parsed raise {
  let depth_base = self.depth
  self.enter()
  let open = self.current
  let frame = self.save_frame()
  let labels = self.labels.length()
  let parameters_base = self.parameter_scratch.length()
  let slots_base = self.parameter_slots.length()
  let scratch = self.scratch.length()
  let quasis = self.quasi_scratch.length()
  self.functions = frame.functions + 1
  self.field_initializer = false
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
  let parameters = self.formal_parameters()
  let count = parameters.nodes.length()
  let rest = count == 1 &&
    self.builder.kind(self.builder.list_at(parameters.nodes, 0)) == RestElement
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
  let body = self.function_body()
  self.validate_formals(parameters, parameters_base, body.id, unique=true)
  self.parameter_scratch.truncate(parameters_base)
  self.parameter_slots.truncate(slots_base)
  self.restore_frame(frame)
  self.labels.truncate(labels)
  self.scratch.truncate(scratch)
  self.quasi_scratch.truncate(quasis)
  let span : @source.Span = { start: open.span.start, end: body.end, }
  let id = self.builder.function_expression(
    None,
    parameters.nodes,
    body.id,
    span,
    flags=(if is_async { @ast.ASYNC } else { 0U }) |
      (if is_generator { @ast.GENERATOR } else { 0U }),
  )
  self.leave()
  { id, start: span.start, end: span.end, facts: 0U, }
}
