///|
/// Payload accounting from observed final capacity and the locked push policy.
///
/// These are allocator-request and copy counts, not OS resident memory. Each
/// buffer is grown exclusively by push. Generated C verifies element widths.
#derive(Debug, ToJson)
pub(all) struct BufferReport {
  name : String
  elements : Int32
  initial_capacity : Int32
  final_capacity : Int32
  element_bytes : Int32
  growths : Int32
  buffer_allocations : Int32
  copied_payload_bytes : UInt64
  cumulative_allocated_payload_bytes : UInt64
  live_payload_bytes : UInt64
}

///|
/// Reconstruct push-only doubling, and reject a toolchain policy mismatch.
fn buffer_report(
  name : String,
  elements : Int32,
  initial : Int32,
  observed : Int32,
  width : Int32,
) -> BufferReport {
  let mut capacity = initial
  let mut growths = 0
  let mut copied = 0UL
  let mut allocated = initial.to_uint64() * width.to_uint64()
  for ;; {
    if capacity >= elements {
      break
    }
    copied += capacity.to_uint64() * width.to_uint64()
    capacity = if capacity == 0 { 8 } else { capacity * 2 }
    allocated += capacity.to_uint64() * width.to_uint64()
    growths += 1
  }
  if capacity != observed {
    abort("Array growth policy differs from the audited toolchain")
  }
  {
    name,
    elements,
    initial_capacity: initial,
    final_capacity: observed,
    element_bytes: width,
    growths,
    buffer_allocations: growths + (if initial > 0 { 1 } else { 0 }),
    copied_payload_bytes: copied,
    cumulative_allocated_payload_bytes: allocated,
    live_payload_bytes: observed.to_uint64() * width.to_uint64(),
  }
}

///|
fn Typed::buffers(
  self : Typed,
  nodes : Int32,
  extras : Int32,
) -> Array[BufferReport] {
  [
    buffer_report(
      "nodes",
      self.nodes.length(),
      nodes,
      self.nodes.capacity(),
      44,
    ),
    buffer_report(
      "extras",
      self.extras.length(),
      extras,
      self.extras.capacity(),
      4,
    ),
  ]
}

///|
fn Soa::buffers(
  self : Soa,
  nodes : Int32,
  extras : Int32,
) -> Array[BufferReport] {
  [
    buffer_report("kind", self.kinds.length(), nodes, self.kinds.capacity(), 4),
    buffer_report("p0", self.p0.length(), nodes, self.p0.capacity(), 4),
    buffer_report("p1", self.p1.length(), nodes, self.p1.capacity(), 4),
    buffer_report("p2", self.p2.length(), nodes, self.p2.capacity(), 4),
    buffer_report(
      "span-start",
      self.starts.length(),
      nodes,
      self.starts.capacity(),
      4,
    ),
    buffer_report(
      "span-end",
      self.ends.length(),
      nodes,
      self.ends.capacity(),
      4,
    ),
    buffer_report(
      "extras",
      self.extras.length(),
      extras,
      self.extras.capacity(),
      4,
    ),
  ]
}

///|
fn Interleaved::buffers(
  self : Interleaved,
  nodes : Int32,
  extras : Int32,
) -> Array[BufferReport] {
  [
    buffer_report("hot", self.hot.length(), nodes * 4, self.hot.capacity(), 4),
    buffer_report(
      "span-start",
      self.starts.length(),
      nodes,
      self.starts.capacity(),
      4,
    ),
    buffer_report(
      "span-end",
      self.ends.length(),
      nodes,
      self.ends.capacity(),
      4,
    ),
    buffer_report(
      "extras",
      self.extras.length(),
      extras,
      self.extras.capacity(),
      4,
    ),
  ]
}
