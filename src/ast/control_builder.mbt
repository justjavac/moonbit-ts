///|
/// Encode an optional child after checking it against the current builder.
fn Builder::optional_child(
  self : Builder,
  child : NodeId?,
) -> UInt32 raise AstError {
  match child {
    Some(child) => {
      self.check_child(child)
      child.raw()
    }
    None => NULL_NODE
  }
}

///|
/// Append if with test/consequent/alternate in source child order.
///
/// The absent alternate is NULL_NODE; child zero remains legal. The record
/// stays in the 16-byte hot table and all required edges are postorder.
pub fn Builder::if_statement(
  self : Builder,
  condition : NodeId,
  consequent : NodeId,
  alternate : NodeId?,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(IfStatement, flags, span)
  self.check_child(condition)
  self.check_child(consequent)
  let alternate = self.optional_child(alternate)
  self.append(
    IfStatement,
    condition.raw(),
    consequent.raw(),
    alternate,
    span,
    flags,
  )
}

///|
/// Append while with test followed by body, using two direct child IDs.
pub fn Builder::while_statement(
  self : Builder,
  condition : NodeId,
  body : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.two_children(WhileStatement, condition, body, span, 0U, flags)
}

///|
/// Append do/while with body before test in source child order.
pub fn Builder::do_while_statement(
  self : Builder,
  body : NodeId,
  condition : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.two_children(DoWhileStatement, body, condition, span, 0U, flags)
}

///|
/// Append for using a four-word record in shared extras.
///
/// Record order is initializer/test/update/body. Optional slots use NULL_NODE,
/// and child access omits absent slots while retaining source order. All flags,
/// capacities and child IDs are checked before any cold words are appended.
pub fn Builder::for_statement(
  self : Builder,
  initializer : NodeId?,
  condition : NodeId?,
  update : NodeId?,
  body : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(ForStatement, flags, span)
  if 4 > self.max_extras - self.extras.length() {
    raise CapacityLimit
  }
  let initializer = self.optional_child(initializer)
  let condition = self.optional_child(condition)
  let update = self.optional_child(update)
  self.check_child(body)
  let first = self.extras.length().reinterpret_as_uint()
  self.extras.push(initializer)
  self.extras.push(condition)
  self.extras.push(update)
  self.extras.push(body.raw())
  self.append(ForStatement, first, 0U, 0U, span, flags)
}

///|
/// Append for/in with direct left/right/body IDs in source order.
pub fn Builder::for_in_statement(
  self : Builder,
  left : NodeId,
  right : NodeId,
  body : NodeId,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(ForInStatement, flags, span)
  self.check_child(left)
  self.check_child(right)
  self.check_child(body)
  self.append(ForInStatement, left.raw(), right.raw(), body.raw(), span, flags)
}

///|
/// Append for/of with direct left/right/body IDs and an independent await bit.
///
/// The bit represents syntax; grammar/source/function validation belongs to
/// the parser. All child fields remain in the 16-byte hot record.
pub fn Builder::for_of_statement(
  self : Builder,
  left : NodeId,
  right : NodeId,
  body : NodeId,
  span : @source.Span,
  is_await~ : Bool = false,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  let flags = flags | (if is_await { FOR_AWAIT } else { 0U })
  self.check_room(ForOfStatement, flags, span)
  self.check_child(left)
  self.check_child(right)
  self.check_child(body)
  self.append(ForOfStatement, left.raw(), right.raw(), body.raw(), span, flags)
}
