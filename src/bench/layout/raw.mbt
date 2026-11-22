///|
/// Fully columnar primitive storage.
priv struct Soa {
  kinds : Array[UInt32]
  p0 : Array[UInt32]
  p1 : Array[UInt32]
  p2 : Array[UInt32]
  starts : Array[UInt32]
  ends : Array[UInt32]
  extras : Array[UInt32]
}

///|
fn Soa::Soa(nodes : Int32, extras : Int32) -> Soa {
  {
    kinds: Array(capacity=nodes),
    p0: Array(capacity=nodes),
    p1: Array(capacity=nodes),
    p2: Array(capacity=nodes),
    starts: Array(capacity=nodes),
    ends: Array(capacity=nodes),
    extras: Array(capacity=extras),
  }
}

///|
/// Four interleaved hot words with separate cold span columns.
priv struct Interleaved {
  hot : Array[UInt32]
  starts : Array[UInt32]
  ends : Array[UInt32]
  extras : Array[UInt32]
}

///|
fn Interleaved::Interleaved(nodes : Int32, extras : Int32) -> Interleaved {
  {
    hot: Array(capacity=nodes * 4),
    starts: Array(capacity=nodes),
    ends: Array(capacity=nodes),
    extras: Array(capacity=extras),
  }
}

///|
priv trait RawStore {
  fn push(Self, UInt32, UInt32, UInt32, UInt32, UInt32, UInt32) -> UInt32
  fn extras(Self) -> Array[UInt32]
}

///|
impl RawStore for Soa with fn push(self, kind, p0, p1, p2, start, end) {
  let index = self.kinds.length().reinterpret_as_uint()
  self.kinds.push(kind)
  self.p0.push(p0)
  self.p1.push(p1)
  self.p2.push(p2)
  self.starts.push(start)
  self.ends.push(end)
  index
}

///|
impl RawStore for Soa with fn extras(self) {
  self.extras
}

///|
impl RawStore for Interleaved with fn push(self, kind, p0, p1, p2, start, end) {
  let index = self.starts.length().reinterpret_as_uint()
  self.hot.push(kind)
  self.hot.push(p0)
  self.hot.push(p1)
  self.hot.push(p2)
  self.starts.push(start)
  self.ends.push(end)
  index
}

///|
impl RawStore for Interleaved with fn extras(self) {
  self.extras
}

///|
fn[T : RawStore] raw_word(store : T, word : UInt32) -> UInt32 {
  let extras = store.extras()
  let first = extras.length().reinterpret_as_uint()
  extras.push(word)
  first
}

///|
fn[T : RawStore] raw_push(
  store : T,
  data : Data,
  start : UInt32,
  end : UInt32,
) -> UInt32 {
  match data {
    Text(kind, p0, p1) => store.push(kind, p0, p1, 0U, start, end)
    Binary(left, right, operator) =>
      store.push(3U, left, right, operator, start, end)
    Unary(kind, child) => store.push(kind, child, 0U, 0U, start, end)
    List(kind, first, len) => store.push(kind, first, len, 0U, start, end)
    Call(callee, first, len) => store.push(4U, callee, first, len, start, end)
    Function(name, parameters, len, body, return_type, flags, types, type_len) => {
      let extras = store.extras()
      let first = extras.length().reinterpret_as_uint()
      extras.push(name)
      extras.push(parameters)
      extras.push(len)
      extras.push(body)
      extras.push(return_type)
      extras.push(flags)
      extras.push(types)
      extras.push(type_len)
      store.push(10U, first, 0U, 0U, start, end)
    }
  }
}

///|
/// Decode a primitive record at the accessor boundary.
fn decode(
  kind : UInt32,
  p0 : UInt32,
  p1 : UInt32,
  p2 : UInt32,
  start : UInt32,
  end : UInt32,
  extras : Array[UInt32],
) -> Node {
  let data = match kind {
    1U | 2U => Text(kind, p0, p1)
    3U => Binary(p0, p1, p2)
    4U => Call(p0, p1, p2)
    5U | 6U => Unary(kind, p0)
    7U | 8U | 9U => List(kind, p0, p1)
    10U => {
      let first = p0.reinterpret_as_int()
      Function(
        extras[first],
        extras[first + 1],
        extras[first + 2],
        extras[first + 3],
        extras[first + 4],
        extras[first + 5],
        extras[first + 6],
        extras[first + 7],
      )
    }
    _ => abort("invalid layout fixture tag")
  }
  { data, start, end, }
}

///|
impl Store for Soa with fn count(self) {
  self.kinds.length()
}

///|
impl Store for Soa with fn word(self, word) {
  raw_word(self, word)
}

///|
impl Store for Soa with fn push(self, data, start, end) {
  raw_push(self, data, start, end)
}

///|
impl Store for Soa with fn word_at(self, index) {
  self.extras[index]
}

///|
impl Store for Soa with fn read(self, index) {
  decode(
    self.kinds[index],
    self.p0[index],
    self.p1[index],
    self.p2[index],
    self.starts[index],
    self.ends[index],
    self.extras,
  )
}

///|
impl Store for Soa with fn clear(self) {
  self.kinds.clear()
  self.p0.clear()
  self.p1.clear()
  self.p2.clear()
  self.starts.clear()
  self.ends.clear()
  self.extras.clear()
}

///|
impl Store for Interleaved with fn count(self) {
  self.starts.length()
}

///|
impl Store for Interleaved with fn word(self, word) {
  raw_word(self, word)
}

///|
impl Store for Interleaved with fn push(self, data, start, end) {
  raw_push(self, data, start, end)
}

///|
impl Store for Interleaved with fn word_at(self, index) {
  self.extras[index]
}

///|
impl Store for Interleaved with fn read(self, index) {
  let first = index * 4
  decode(
    self.hot[first],
    self.hot[first + 1],
    self.hot[first + 2],
    self.hot[first + 3],
    self.starts[index],
    self.ends[index],
    self.extras,
  )
}

///|
impl Store for Interleaved with fn clear(self) {
  self.hot.clear()
  self.starts.clear()
  self.ends.clear()
  self.extras.clear()
}
