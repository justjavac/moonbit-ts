///|
/// Bounded delta-debugging result; one_minimal claims only byte-deletion minimality.
pub(all) struct Minimized {
  bytes : Bytes
  attempts : Int32
  one_minimal : Bool
}

///|
/// Reduce a reproducible failure without exceeding the predicate-call budget.
pub fn minimize(
  input : BytesView,
  fails : (BytesView) -> Bool,
  max_attempts~ : Int32 = 512,
) -> Minimized {
  let mut bytes = input.to_owned()
  let mut attempts = 0
  if max_attempts <= 0 {
    return { bytes, attempts, one_minimal: false, }
  }
  attempts += 1
  if !fails(bytes) {
    return { bytes, attempts, one_minimal: false, }
  }
  let mut groups = 2
  while bytes.length() > 0 && attempts < max_attempts {
    let width = (bytes.length() + groups - 1) / groups
    let mut changed = false
    let mut start = 0
    while start < bytes.length() && attempts < max_attempts {
      let end = Int32::min(start + width, bytes.length())
      let buffer = @buffer.Buffer()
      buffer.write_bytesview(bytes[:start])
      buffer.write_bytesview(bytes[end:])
      let candidate = buffer.to_bytes()
      attempts += 1
      if fails(candidate) {
        bytes = candidate
        groups = Int32::max(2, groups - 1)
        changed = true
        break
      }
      start = end
    }
    if !changed {
      if start < bytes.length() {
        break
      }
      if groups >= bytes.length() {
        return { bytes, attempts, one_minimal: true, }
      }
      groups = Int32::min(bytes.length(), groups * 2)
    }
  }
  { bytes, attempts, one_minimal: bytes.length() == 0, }
}
