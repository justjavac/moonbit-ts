///|
/// Append a static initialization block with a checked statement-list payload.
///
/// The span starts at the static keyword and includes the closing brace. The
/// hot record stores body start/length/reserved zero; there is no Block wrapper
/// or extra cold record. Children must already exist and be statement-list
/// items. Invalid ranges, children, flags and capacity leave buffers unchanged.
pub fn Builder::static_block(
  self : Builder,
  body : IndexRange,
  span : @source.Span,
  flags~ : UInt32 = 0U,
) -> NodeId raise AstError {
  self.check_room(StaticBlock, flags, span)
  self.check_list(body)
  for index in 0..<body.length() {
    if !self.kind(self.list_at(body, index)).is_statement_list_item() {
      raise InvalidPayload
    }
  }
  self.append(
    StaticBlock,
    body.start().reinterpret_as_uint(),
    body.length().reinterpret_as_uint(),
    0U,
    span,
    flags,
  )
}
