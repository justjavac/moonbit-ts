///|
/// Typed union array with one shared list buffer, without duplicate payloads.
priv struct Typed {
  nodes : Array[Node]
  extras : Array[UInt32]
}

///|
fn Typed::Typed(nodes : Int32, extras : Int32) -> Typed {
  { nodes: Array(capacity=nodes), extras: Array(capacity=extras), }
}

///|
impl Store for Typed with fn count(self) {
  self.nodes.length()
}

///|
impl Store for Typed with fn word(self, word) {
  let first = self.extras.length().reinterpret_as_uint()
  self.extras.push(word)
  first
}

///|
impl Store for Typed with fn push(self, data, start, end) {
  let index = self.nodes.length().reinterpret_as_uint()
  self.nodes.push({ data, start, end, })
  index
}

///|
impl Store for Typed with fn read(self, index) {
  self.nodes[index]
}

///|
impl Store for Typed with fn word_at(self, index) {
  self.extras[index]
}

///|
impl Store for Typed with fn walk(self, spans) {
  fingerprint(self, spans)
}

///|
impl Store for Typed with fn clear(self) {
  self.nodes.clear()
  self.extras.clear()
}
