///|
/// Append await with one required operand in the sixteen-byte hot record.
///
/// Await has UnaryExpression binding strength. The parser checks the enclosing
/// async/module context and rejects parameter initializers; the AST preserves
/// the operand without converting source bytes or allocating an extras record.
pub fn Builder::await_expression(
  self : Builder,
  argument : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.one_child(AwaitExpression, argument, span, 0U, 0U, flags)
}

///|
/// Append yield with an explicit nullable operand and an independent delegate bit.
///
/// Child zero remains valid; NULL_NODE represents bare yield. Delegated yield
/// requires an operand and is rejected before any table write when absent.
/// Line terminators and AssignmentExpression/In permissions belong to the parser.
pub fn Builder::yield_expression(
  self : Builder,
  argument : NodeId?,
  span : @source.Span,
  delegate~ : Bool = false,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(YieldExpression, flags, span)
  if delegate && argument is None {
    raise InvalidPayload
  }
  if argument is Some(argument) {
    self.check_child(argument)
  }
  self.append(
    YieldExpression,
    match argument {
      Some(argument) => argument.raw()
      None => NULL_NODE
    },
    if delegate {
      1U
    } else {
      0U
    },
    0U,
    span,
    flags,
  )
}
