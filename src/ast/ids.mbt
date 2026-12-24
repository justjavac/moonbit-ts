///|
/// Sentinel stored in primitive node buffers for an absent child.
///
/// Node zero is a valid index and must never represent an absent child.
pub const NULL_NODE : UInt32 = 0xffffffffU

///|
/// A compact node identity within one tree.
///
/// Hot storage uses the raw UInt32 value. This semantic wrapper is used at API
/// boundaries; a NodeId does not establish ownership of a particular tree.
#derive(Debug, Eq, Hash)
pub struct NodeId(UInt32)

///|
/// Construct a node ID from a nonnegative index supported by MoonBit arrays.
pub fn NodeId::from_index(index : Int32) -> NodeId? {
  if index < 0 {
    None
  } else {
    Some(NodeId(index.reinterpret_as_uint()))
  }
}

///|
/// Validate a raw ID, rejecting the null sentinel and indices beyond Int32.
pub fn NodeId::from_raw(raw : UInt32) -> NodeId? {
  if raw > 0x7fffffffU {
    None
  } else {
    Some(NodeId(raw))
  }
}

///|
/// Read the compact index for primitive AST and child-list storage.
#inline
pub fn NodeId::raw(self : NodeId) -> UInt32 {
  self.0
}

///|
/// Compute a strided buffer offset without signed overflow.
///
/// This checks multiplication only. The owning table must separately verify
/// that the complete record is within its actual backing buffer.
pub fn NodeId::word_offset(self : NodeId, stride : Int32) -> Int32? {
  if stride <= 0 || self.0 > (0x7fffffff / stride).reinterpret_as_uint() {
    None
  } else {
    Some(self.0.reinterpret_as_int() * stride)
  }
}

///|
/// A checked range into one table, represented by start and length.
///
/// Ranges remain meaningful only in the table and snapshot that created them;
/// bounds must be revalidated when supplied to a different table.
#derive(Debug, Eq)
#valtype
pub struct IndexRange {
  start : Int32
  len : Int32
}

///|
/// Create a range bounded by total, avoiding overflow in start + len.
pub fn IndexRange::checked(
  start : Int32,
  len : Int32,
  total : Int32,
) -> IndexRange? {
  if start < 0 || len < 0 || total < 0 || start > total || len > total - start {
    None
  } else {
    Some({ start, len, })
  }
}

///|
/// Read the first element index.
pub fn IndexRange::start(self : IndexRange) -> Int32 {
  self.start
}

///|
/// Read the number of elements, which may be zero at the end of a table.
pub fn IndexRange::length(self : IndexRange) -> Int32 {
  self.len
}

///|
/// Read the exclusive end; construction guarantees this addition cannot overflow.
pub fn IndexRange::end(self : IndexRange) -> Int32 {
  self.start + self.len
}

///|
/// Revalidate the range against another table length before indexing.
#inline
pub fn IndexRange::fits(self : IndexRange, total : Int32) -> Bool {
  self.start >= 0 &&
  self.len >= 0 &&
  total >= self.start &&
  self.len <= total - self.start
}

///|
/// A revision-aware node reference within its owning compiler session.
///
/// It stores identity, not the source bytes. Resolve it through the owning
/// Program or snapshot and check the actual node count before reading nodes.
#derive(Debug, Eq)
pub struct NodeRef {
  file_id : @source.FileId
  generation : @source.Generation
  node_id : NodeId
}

///|
/// Capture the source identity associated with a node in that snapshot.
pub fn NodeRef::NodeRef(
  source : @source.SourceText,
  node_id : NodeId,
) -> NodeRef {
  { file_id: source.file_id(), generation: source.generation(), node_id, }
}

///|
/// Check file and revision identity before resolving the node in an owning tree.
pub fn NodeRef::belongs_to(self : NodeRef, source : @source.SourceText) -> Bool {
  self.file_id == source.file_id() && self.generation == source.generation()
}

///|
/// Read the tree-local ID after checking the snapshot identity.
pub fn NodeRef::node_id(self : NodeRef) -> NodeId {
  self.node_id
}
