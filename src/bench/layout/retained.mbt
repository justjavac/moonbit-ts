///|
/// One isolated memory-probe owner; it never publishes a mutable store.
priv enum Held {
  TypedValue(Typed)
  SoaValue(Soa)
  InterleavedValue(Interleaved)
  CompactValue(Compact)
}

///|
/// Native memory probe storage, kept separate from the timing experiment.
#warnings("-pub_struct_all_private")
pub struct Retained {
  priv mut value : Held?
}

///|
/// Create an empty owner so the process can first record its runtime baseline.
pub fn Retained::Retained() -> Retained {
  { value: None, }
}

///|
/// Replace the held fixture only after validating the bounded parameters.
pub fn Retained::load(
  self : Retained,
  layout : String,
  groups : Int32,
  reserve_percent : Int32,
) -> Bool {
  if groups < 1 ||
    groups > 100_000 ||
    !(reserve_percent == 0 ||
    reserve_percent == 50 ||
    reserve_percent == 100 ||
    reserve_percent == 200) {
    return false
  }
  let nodes = (groups * 13 + 1) * reserve_percent / 100
  match layout {
    "compact" => {
      let value = Compact(nodes, groups * 17 * reserve_percent / 100)
      populate(value, groups)
      self.value = Some(CompactValue(value))
    }
    "typed" => {
      let value = Typed(nodes, groups * 9 * reserve_percent / 100)
      populate(value, groups)
      self.value = Some(TypedValue(value))
    }
    "soa" => {
      let value = Soa(nodes, groups * 17 * reserve_percent / 100)
      populate(value, groups)
      self.value = Some(SoaValue(value))
    }
    "interleaved" => {
      let value = Interleaved(nodes, groups * 17 * reserve_percent / 100)
      populate(value, groups)
      self.value = Some(InterleavedValue(value))
    }
    _ => return false
  }
  true
}

///|
/// Read every logical field before the parent queries committed/resident memory.
pub fn Retained::checksum(self : Retained) -> UInt64? {
  match self.value {
    None => None
    Some(TypedValue(value)) => Some(fingerprint(value, true))
    Some(SoaValue(value)) => Some(fingerprint(value, true))
    Some(InterleavedValue(value)) => Some(fingerprint(value, true))
    Some(CompactValue(value)) => Some(fingerprint(value, true))
  }
}

///|
/// Remove the only store reference so native RC can release its buffers.
pub fn Retained::release(self : Retained) -> Unit {
  self.value = None
}
