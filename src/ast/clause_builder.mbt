///|
/// Check a required child's schema kind before publishing a typed clause.
fn Builder::require_kind(
  self : Builder,
  id : NodeId,
  kind : NodeKind,
) -> Unit raise AstError {
  self.check_child(id)
  if (self.hot[id.raw().reinterpret_as_int()].kind_flags & 0xffffU) != kind.id() {
    raise InvalidPayload
  }
}

///|
/// Append a switch with discriminant followed by an ordered case list.
///
/// Every list child must be SwitchCase. Empty switches are valid; case order
/// and nullable case tests are retained without per-clause child arrays.
pub fn Builder::switch_statement(
  self : Builder,
  discriminant : NodeId,
  cases : IndexRange,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(SwitchStatement, flags, span)
  self.check_child(discriminant)
  self.check_list(cases)
  for index in cases.start()..<cases.end() {
    self.require_kind(NodeId(self.extras[index]), SwitchCase)
  }
  self.append(
    SwitchStatement,
    discriminant.raw(),
    cases.start().reinterpret_as_uint(),
    cases.length().reinterpret_as_uint(),
    span,
    flags,
  )
}

///|
/// Append case/default with a nullable test and ordered statement-list range.
///
/// None represents default. The three hot words contain test/start/length;
/// full clause ordering, duplicate-default and scope rules belong to parsing.
pub fn Builder::switch_case(
  self : Builder,
  condition : NodeId?,
  consequent : IndexRange,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(SwitchCase, flags, span)
  let condition = self.optional_child(condition)
  self.check_list(consequent)
  for index in consequent.start()..<consequent.end() {
    let id = NodeId(self.extras[index])
    guard NodeKind::from_id(
        self.hot[id.raw().reinterpret_as_int()].kind_flags & 0xffffU,
      )
      is Some(kind) &&
      kind.is_statement_list_item() else {
      raise InvalidPayload
    }
  }
  self.append(
    SwitchCase,
    condition,
    consequent.start().reinterpret_as_uint(),
    consequent.length().reinterpret_as_uint(),
    span,
    flags,
  )
}

///|
/// Append try with its block, optional catch and optional finalizer in order.
///
/// Blocks and CatchClause kinds are checked before any write. A normal try
/// requires a handler or finalizer; RECOVERED permits a diagnosed missing one.
pub fn Builder::try_statement(
  self : Builder,
  block : NodeId,
  handler : NodeId?,
  finalizer : NodeId?,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(TryStatement, flags, span)
  self.require_kind(block, Block)
  if handler is Some(handler) {
    self.require_kind(handler, CatchClause)
  }
  if finalizer is Some(finalizer) {
    self.require_kind(finalizer, Block)
  }
  if handler is None && finalizer is None && (flags & RECOVERED) == 0U {
    raise InvalidPayload
  }
  self.append(
    TryStatement,
    block.raw(),
    self.optional_child(handler),
    self.optional_child(finalizer),
    span,
    flags,
  )
}

///|
/// Append catch with an optional binding parameter followed by its Block.
///
/// Parameter grammar is validated by the parser. Optional catch binding uses
/// NULL_NODE and never requires a synthetic parameter or extra record.
pub fn Builder::catch_clause(
  self : Builder,
  parameter : NodeId?,
  body : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(CatchClause, flags, span)
  let parameter = self.optional_child(parameter)
  self.require_kind(body, Block)
  self.append(CatchClause, parameter, body.raw(), 0U, span, flags)
}

///|
/// Append with using direct object/body IDs; strict legality belongs to parsing.
pub fn Builder::with_statement(
  self : Builder,
  object_node : NodeId,
  body : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.two_children(WithStatement, object_node, body, span, 0U, flags)
}

///|
/// Append throw with its required argument; newline restrictions belong to parsing.
pub fn Builder::throw_statement(
  self : Builder,
  argument : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(ThrowStatement, flags, span)
  self.check_child(argument)
  self.append(ThrowStatement, argument.raw(), 0U, 0U, span, flags)
}

///|
/// Append an optional-label jump without allocating a per-jump record.
fn Builder::jump_statement(
  self : Builder,
  kind : NodeKind,
  label : NodeId?,
  span : @source.Span,
  flags : UInt32,
) -> NodeId raise AstError {
  self.check_room(kind, flags, span)
  if label is Some(label) {
    self.require_kind(label, Identifier)
  }
  self.append(kind, self.optional_child(label), 0U, 0U, span, flags)
}

///|
/// Append break with an optional Identifier label in its first hot word.
pub fn Builder::break_statement(
  self : Builder,
  label : NodeId?,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.jump_statement(BreakStatement, label, span, flags)
}

///|
/// Append continue with an optional Identifier label in its first hot word.
pub fn Builder::continue_statement(
  self : Builder,
  label : NodeId?,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.jump_statement(ContinueStatement, label, span, flags)
}

///|
/// Append a label Identifier followed by its Statement body.
///
/// Duplicate labels and iteration targets belong to the parser's label stack;
/// the public AST retains the raw spelling and the source-order edge pair.
pub fn Builder::labeled_statement(
  self : Builder,
  label : NodeId,
  body : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(LabeledStatement, flags, span)
  self.require_kind(label, Identifier)
  self.check_child(body)
  self.append(LabeledStatement, label.raw(), body.raw(), 0U, span, flags)
}

///|
/// Append debugger without child IDs or extra words.
pub fn Builder::debugger_statement(
  self : Builder,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.append(DebuggerStatement, 0U, 0U, 0U, span, flags)
}
