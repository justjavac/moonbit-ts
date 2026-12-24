///|
/// Read an appended physical value while retaining the builder's ownership.
fn Builder::record(self : Builder, id : NodeId) -> HotNode raise AstError {
  self.check_child(id)
  self.hot[id.raw().reinterpret_as_int()]
}

///|
/// Read an appended node through the same typed projection as Tree.data.
///
/// No Tree is published or allocated. Reading remains valid after finish,
/// but every editing method rejects all aliases of a frozen builder.
pub fn Builder::data(self : Builder, id : NodeId) -> NodeData raise AstError {
  project_data(self.record(id), self.extras)
}

///|
/// Read the packed kind and flag word after checking its index.
#inline
fn Builder::kind_flags(self : Builder, id : NodeId) -> UInt32 raise AstError {
  self.check_child(id)
  self.hot.unsafe_get(id.raw().reinterpret_as_int()).kind_flags
}

///|
/// Read the stable kind of an appended node without exposing mutable storage.
pub fn Builder::kind(self : Builder, id : NodeId) -> NodeKind raise AstError {
  match NodeKind::from_id(self.kind_flags(id) & 0xffffU) {
    Some(kind) => kind
    None => raise InvalidPayload
  }
}

///|
/// Read appended syntax flags without publishing or allocating a Tree.
///
/// The packed flag word is returned as UInt32; its allowed bits depend on
/// the node kind. Unknown source-local NodeIds are rejected before reading.
/// This is a read-only operation, including after finish freezes every
/// builder alias, and does not expose the mutable hot buffer.
pub fn Builder::flags(self : Builder, id : NodeId) -> UInt32 raise AstError {
  self.kind_flags(id) >> 16
}

///|
/// Read the source byte interval of an appended node.
pub fn Builder::span(
  self : Builder,
  id : NodeId,
) -> @source.Span raise AstError {
  ignore(self.record(id))
  self.spans[id.raw().reinterpret_as_int()]
}

///|
/// Read a source-ordered child from the builder's checked shared extras range.
pub fn Builder::list_at(
  self : Builder,
  range : IndexRange,
  index : Int32,
) -> NodeId raise AstError {
  if !range.fits(self.extras.length()) || index < 0 || index >= range.length() {
    raise InvalidRange
  }
  let raw = self.extras[range.start() + index]
  if raw > 0x7fffffffU {
    raise InvalidPayload
  }
  let id = NodeId(raw)
  ignore(self.record(id))
  id
}

///|
/// Check the edit boundary before mutating any unpublished scalar record.
fn Builder::edit_record(self : Builder, id : NodeId) -> HotNode raise AstError {
  if self.closed {
    raise FrozenBuilder
  }
  if self.active_checkpoints is Some(active) &&
    !active.is_empty() &&
    id.raw() < active[0].nodes.reinterpret_as_uint() {
    raise CommittedNode(id)
  }
  self.record(id)
}

///|
/// Reclassify a cover node as a pattern in place without changing IDs or spans.
///
/// Array/object/spread/plain-assignment/init-property covers are accepted;
/// already classified patterns are idempotent. Compound defaults, methods and
/// accessors are rejected before any write. Grammar target checks belong to
/// the parser. This operation is valid only before finish.
pub fn Builder::reinterpret_pattern(
  self : Builder,
  id : NodeId,
) -> Unit raise AstError {
  let node = self.edit_record(id)
  let (kind, metadata) = match self.kind(id) {
    ArrayExpression => (NodeKind::ArrayPattern, node.p2)
    ObjectExpression => (NodeKind::ObjectPattern, node.p2)
    SpreadElement => (NodeKind::RestElement, node.p2)
    AssignmentExpression => {
      if node.p2 != Assign.id() {
        raise InvalidPayload
      }
      (NodeKind::AssignmentPattern, 0U)
    }
    ObjectProperty => {
      if node.p2 > 31U || (node.p2 & 7U) != 0U || (node.p2 & 24U) == 24U {
        raise InvalidPayload
      }
      (NodeKind::PatternProperty, (node.p2 >> 3) & 3U)
    }
    ArrayPattern
    | ObjectPattern
    | RestElement
    | AssignmentPattern
    | PatternProperty => return
    _ => raise InvalidPayload
  }
  let flags = node.kind_flags >> 16
  if (flags & kind.allowed_flags()) != flags {
    raise InvalidFlags(flags)
  }
  self.write_record(id, {
    kind_flags: kind.id() | (flags << 16),
    p0: node.p0,
    p1: node.p1,
    p2: metadata,
  })
}

///|
/// Change an unpublished Identifier role without touching its raw source span.
pub fn Builder::set_identifier_role(
  self : Builder,
  id : NodeId,
  role : IdentifierRole,
) -> Unit raise AstError {
  let node = self.edit_record(id)
  if self.kind(id) != Identifier {
    raise InvalidPayload
  }
  self.write_record(id, { ..node, p2: role.id(), })
}

///|
/// Replace an unpublished diagnosed target with a source-backed ErrorNode.
///
/// The original span is preserved by default. An explicit checked span can
/// include omitted source grouping; nested transactions also restore its old
/// cold span. Invalid spans and committed prefixes are rejected before writing.
pub fn Builder::recover_node(
  self : Builder,
  id : NodeId,
  span? : @source.Span,
) -> Unit raise AstError {
  ignore(self.edit_record(id))
  self.write_record(
    id,
    {
      kind_flags: NodeKind::ErrorNode.id() | (RECOVERED << 16),
      p0: 0U,
      p1: 0U,
      p2: 0U,
    },
    span?,
  )
}
