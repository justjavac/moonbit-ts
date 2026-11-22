///|
/// Four adjacent words in one native inline value.
#valtype
priv struct HotRecord {
  kind : UInt32
  p0 : UInt32
  p1 : UInt32
  p2 : UInt32
}

///|
/// Cold positions in an independent native inline value array.
#valtype
priv struct ColdSpan {
  start : UInt32
  end : UInt32
}

///|
/// Interleaved native values reduce append checks without enlarging records.
priv struct Compact {
  hot : Array[HotRecord]
  spans : Array[ColdSpan]
  extras : Array[UInt32]
}

///|
fn Compact::Compact(nodes : Int32, extras : Int32) -> Compact {
  {
    hot: Array(capacity=nodes),
    spans: Array(capacity=nodes),
    extras: Array(capacity=extras),
  }
}

///|
impl RawStore for Compact with fn push(self, kind, p0, p1, p2, start, end) {
  let index = self.hot.length().reinterpret_as_uint()
  self.hot.push({ kind, p0, p1, p2, })
  self.spans.push({ start, end, })
  index
}

///|
impl RawStore for Compact with fn extras(self) {
  self.extras
}

///|
impl Store for Compact with fn count(self) {
  self.hot.length()
}

///|
impl Store for Compact with fn word(self, word) {
  raw_word(self, word)
}

///|
impl Store for Compact with fn push(self, data, start, end) {
  raw_push(self, data, start, end)
}

///|
impl Store for Compact with fn read(self, index) {
  let node = self.hot[index]
  let span = self.spans[index]
  decode(
    node.kind,
    node.p0,
    node.p1,
    node.p2,
    span.start,
    span.end,
    self.extras,
  )
}

///|
impl Store for Compact with fn word_at(self, index) {
  self.extras[index]
}

///|
impl Store for Compact with fn walk(self, spans) {
  raw_fingerprint(self, spans)
}

///|
impl Store for Compact with fn clear(self) {
  self.hot.clear()
  self.spans.clear()
  self.extras.clear()
}

///|
impl RawRead for Compact with fn fields(self, index) {
  let node = self.hot[index]
  let span = self.spans[index]
  {
    kind: node.kind,
    p0: node.p0,
    p1: node.p1,
    p2: node.p2,
    start: span.start,
    end: span.end,
  }
}

///|
fn Compact::buffers(
  self : Compact,
  nodes : Int32,
  extras : Int32,
) -> Array[BufferReport] {
  [
    buffer_report(
      "hot-record",
      self.hot.length(),
      nodes,
      self.hot.capacity(),
      16,
    ),
    buffer_report(
      "span-record",
      self.spans.length(),
      nodes,
      self.spans.capacity(),
      8,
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
