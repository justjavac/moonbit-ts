///|
/// Scalar record used by hot primitive loops, without a maximum-sized union.
#valtype
priv struct RawNode {
  kind : UInt32
  p0 : UInt32
  p1 : UInt32
  p2 : UInt32
  start : UInt32
  end : UInt32
}

///|
priv trait RawRead: Store + RawStore {
  fn fields(Self, Int32) -> RawNode
}

///|
impl RawRead for Soa with fn fields(self, index) {
  {
    kind: self.kinds[index],
    p0: self.p0[index],
    p1: self.p1[index],
    p2: self.p2[index],
    start: self.starts[index],
    end: self.ends[index],
  }
}

///|
impl RawRead for Interleaved with fn fields(self, index) {
  let first = index * 4
  {
    kind: self.hot[first],
    p0: self.hot[first + 1],
    p1: self.hot[first + 2],
    p2: self.hot[first + 3],
    start: self.starts[index],
    end: self.ends[index],
  }
}

///|
/// Perform the same logical hash directly on raw fields, including all payloads.
fn[T : RawRead] raw_fingerprint(store : T, spans : Bool) -> UInt64 {
  let extras = RawStore::extras(store)
  let mut hash = 0xcbf29ce484222325UL
  for index in 0..<Store::count(store) {
    let node = store.fields(index)
    match node.kind {
      1U | 2U => hash = mix(mix(mix(hash, node.kind), node.p0), node.p1)
      3U => hash = mix(mix(mix(mix(hash, 3U), node.p0), node.p1), node.p2)
      4U =>
        hash = mix_list(store, mix(mix(hash, 4U), node.p0), node.p1, node.p2)
      5U | 6U => hash = mix(mix(hash, node.kind), node.p0)
      7U | 8U | 9U =>
        hash = mix_list(store, mix(hash, node.kind), node.p0, node.p1)
      10U => {
        let first = node.p0.reinterpret_as_int()
        hash = mix_list(
          store,
          mix(mix(hash, 10U), extras[first]),
          extras[first + 1],
          extras[first + 2],
        )
        hash = mix(
          mix(mix(hash, extras[first + 3]), extras[first + 4]),
          extras[first + 5],
        )
        hash = mix_list(store, hash, extras[first + 6], extras[first + 7])
      }
      _ => abort("invalid layout fixture tag")
    }
    if spans {
      hash = mix(mix(hash, node.start), node.end)
    }
  }
  hash
}

///|
impl Store for Soa with fn walk(self, spans) {
  raw_fingerprint(self, spans)
}

///|
impl Store for Interleaved with fn walk(self, spans) {
  raw_fingerprint(self, spans)
}
