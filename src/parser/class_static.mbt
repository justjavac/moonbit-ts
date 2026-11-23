///|
/// Parse static initialization in a strict frame without a synthetic Block.
fn Context::class_static_block(self : Context) -> @ast.NodeId raise {
  let token = self.current
  let frame = self.save_frame()
  let depth_base = self.depth
  let scratch = self.scratch.length()
  let quasis = self.quasi_scratch.length()
  let labels = self.labels.length()
  let parameters = self.parameter_scratch.length()
  let slots = self.parameter_slots.length()
  let diagnostics = self.diagnostics.length()
  self.enter()
  self.functions = 0
  // +Await reserves the keyword and arrow formals. Direct suspension is an
  // early error; ordinary arrow bodies and functions rebuild their permission.
  self.await_context = true
  self.yield_context = false
  self.in_parameters = false
  self.class_initializer = Static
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
  self.advance()
  let open = self.current
  ignore(self.expect(LeftBrace, "'{'"))
  let items = self.statement_list(in_block=true, open.span.end)
  let end = if self.current.kind == RightBrace {
    let end = self.current.span.end
    self.advance()
    end
  } else {
    ignore(self.expect(RightBrace, "'}'"))
    self.current.span.start
  }
  let id = self.builder.static_block(
    items.body,
    { start: token.span.start, end, },
    flags=if self.diagnostics.length() > diagnostics {
      @ast.RECOVERED
    } else {
      0U
    },
  )
  self.restore_frame(frame)
  self.scratch.truncate(scratch)
  self.quasi_scratch.truncate(quasis)
  self.labels.truncate(labels)
  self.parameter_scratch.truncate(parameters)
  self.parameter_slots.truncate(slots)
  self.leave()
  id
}

///|
/// The static body's +Await grammar reserves names without permitting suspension.
fn Context::check_static_await(self : Context, span : @source.Span) -> Unit {
  if self.class_initializer == Static && self.functions == 0 {
    self.error(InvalidStaticAwait, span)
  }
}
