///|
/// Inline identity and scalar buffer frontiers of one active transaction.
#valtype
priv struct CheckpointMark {
  nonce : UInt64
  nodes : Int32
  extras : Int32
  edits : Int32
}

///|
/// Only edits of outer candidates preceding a nested checkpoint need an undo.
#valtype
priv struct NodeEdit {
  id : NodeId
  previous : HotNode
  previous_span : @source.Span
}

///|
/// Owning, single-use AST transaction without a copy of any syntax buffer.
///
/// Commit consumes the latest handle. Rewind consumes this handle and every
/// younger handle, restores nested edits, then truncates nodes/spans/extras.
/// Provisional NodeIds in discarded ranges must be dropped by the caller;
/// integer IDs alone cannot distinguish a subsequently reused array index.
#valtype
#warnings("-pub_struct_all_private")
pub struct Checkpoint {
  priv owner : Builder
  priv depth : Int32
  priv mark : CheckpointMark
}

///|
/// Invalid handles and configured transaction depth limits do not mutate buffers.
#derive(Debug, Eq)
pub(all) suberror CheckpointError {
  ForeignBuilder
  Expired
  NotLatest
  LimitExceeded
  FrozenBuilder
}

///|
/// Begin a bounded transaction; marker and undo arrays are allocated on demand.
///
/// Nodes preceding the outermost checkpoint become a frozen committed prefix.
/// Controlled cover edits apply only to candidates appended after that prefix.
/// Active undo entries are bounded by max_nodes as well as parser work limits.
pub fn Builder::checkpoint(self : Builder) -> Checkpoint raise CheckpointError {
  if self.closed {
    raise FrozenBuilder
  }
  if self.max_checkpoints == 0 || self.checkpoint_nonce == 0xffffffffffffffffUL {
    raise LimitExceeded
  }
  let active = match self.active_checkpoints {
    Some(active) => active
    None => {
      let active : Array[CheckpointMark] = []
      self.active_checkpoints = Some(active)
      active
    }
  }
  if active.length() >= self.max_checkpoints {
    raise LimitExceeded
  }
  self.checkpoint_nonce += 1UL
  let mark : CheckpointMark = {
    nonce: self.checkpoint_nonce,
    nodes: self.hot.length(),
    extras: self.extras.length(),
    edits: match self.edits {
      Some(edits) => edits.length()
      None => 0
    },
  }
  let checkpoint : Checkpoint = { owner: self, depth: active.length(), mark, }
  active.push(mark)
  checkpoint
}

///|
/// Validate identity, frontiers and optional latest-only rule before any write.
fn Builder::checkpoint_stack(
  self : Builder,
  checkpoint : Checkpoint,
  latest~ : Bool,
) -> Array[CheckpointMark] raise CheckpointError {
  if !physical_equal(self, checkpoint.owner) {
    raise ForeignBuilder
  }
  if self.closed {
    raise FrozenBuilder
  }
  guard self.active_checkpoints is Some(active) else { raise Expired }
  if checkpoint.depth < 0 || checkpoint.depth >= active.length() {
    raise Expired
  }
  let saved = checkpoint.mark
  let mark = active[checkpoint.depth]
  if saved.nonce != mark.nonce ||
    saved.nodes != mark.nodes ||
    saved.extras != mark.extras ||
    saved.edits != mark.edits ||
    saved.nodes > self.hot.length() ||
    saved.nodes > self.spans.length() ||
    saved.extras > self.extras.length() ||
    saved.edits >
    (match self.edits {
      Some(edits) => edits.length()
      None => 0
    }) {
    raise Expired
  }
  if latest && checkpoint.depth != active.length() - 1 {
    raise NotLatest
  }
  active
}

///|
/// Read-only preflight for a transaction shared with scanner/parser state.
///
/// Call on every participating owner before committing or rewinding any owner.
/// This does not consume the handle. A successful preflight is valid until the
/// same builder is mutated, committed, rewound or finished.
pub fn Builder::preflight_checkpoint(
  self : Builder,
  checkpoint : Checkpoint,
  latest~ : Bool = false,
) -> Unit raise CheckpointError {
  ignore(self.checkpoint_stack(checkpoint, latest~))
}

///|
/// Commit the latest transaction, retaining nested edits for its parent's rewind.
pub fn Builder::commit(
  self : Builder,
  checkpoint : Checkpoint,
) -> Unit raise CheckpointError {
  let active = self.checkpoint_stack(checkpoint, latest=true)
  active.truncate(checkpoint.depth)
  if active.is_empty() && self.edits is Some(edits) {
    edits.truncate(0)
  }
}

///|
/// Restore candidate edits before truncating buffers and consume younger handles.
pub fn Builder::rewind(
  self : Builder,
  checkpoint : Checkpoint,
) -> Unit raise CheckpointError {
  let active = self.checkpoint_stack(checkpoint, latest=false)
  let mark = checkpoint.mark
  if self.edits is Some(edits) {
    for i = edits.length(); i > mark.edits; {
      let edit = edits[i - 1]
      self.hot[edit.id.raw().reinterpret_as_int()] = edit.previous
      self.spans[edit.id.raw().reinterpret_as_int()] = edit.previous_span
      continue i - 1
    }
    edits.truncate(mark.edits)
  }
  self.hot.truncate(mark.nodes)
  self.spans.truncate(mark.nodes)
  self.extras.truncate(mark.extras)
  active.truncate(checkpoint.depth)
}

///|
/// Journal an outer candidate only after the caller has validated the new record.
fn Builder::write_record(
  self : Builder,
  id : NodeId,
  record : HotNode,
  span? : @source.Span,
) -> Unit raise AstError {
  let previous = self.edit_record(id)
  if span is Some(span) && (!span.is_valid() || span.end > self.source.length()) {
    raise InvalidSpan(span)
  }
  if self.active_checkpoints is Some(active) &&
    active.length() > 1 &&
    id.raw() < active[active.length() - 1].nodes.reinterpret_as_uint() {
    let edits = match self.edits {
      Some(edits) => edits
      None => {
        let edits : Array[NodeEdit] = []
        self.edits = Some(edits)
        edits
      }
    }
    if edits.length() >= self.max_nodes {
      raise CapacityLimit
    }
    edits.push({
      id,
      previous,
      previous_span: self.spans[id.raw().reinterpret_as_int()],
    })
  }
  self.hot[id.raw().reinterpret_as_int()] = record
  if span is Some(span) {
    self.spans[id.raw().reinterpret_as_int()] = span
  }
}
