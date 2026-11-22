///|
/// Logical benchmark nodes, including an eight-word function payload.
#valtype
priv enum Data {
  Text(UInt32, UInt32, UInt32)
  Binary(UInt32, UInt32, UInt32)
  Unary(UInt32, UInt32)
  List(UInt32, UInt32, UInt32)
  Call(UInt32, UInt32, UInt32)
  Function(UInt32, UInt32, UInt32, UInt32, UInt32, UInt32, UInt32, UInt32)
}

///|
/// A typed value node; its actual C representation is audited after building.
#valtype
priv struct Node {
  data : Data
  start : UInt32
  end : UInt32
}

///|
/// Construction operations shared by the three monomorphized experiments.
priv trait Store {
  fn count(Self) -> Int32
  fn word(Self, UInt32) -> UInt32
  fn push(Self, Data, UInt32, UInt32) -> UInt32
  fn read(Self, Int32) -> Node
  fn word_at(Self, Int32) -> UInt32
  fn walk(Self, Bool) -> UInt64
  fn clear(Self) -> Unit
}

///|
/// Build identical postorder graphs without materializing an input object tree.
fn[T : Store] populate(store : T, groups : Int32) -> Unit {
  for group in 0..<groups {
    let base = (group * 16).reinterpret_as_uint()
    let name = store.push(Text(1U, base, base + 1U), base, base + 1U)
    let a = store.push(Text(1U, base + 1U, base + 2U), base + 1U, base + 2U)
    let b = store.push(Text(1U, base + 2U, base + 3U), base + 2U, base + 3U)
    let number = store.push(
      Text(2U, base + 3U, base + 4U),
      base + 3U,
      base + 4U,
    )
    let plus = store.push(Binary(a, number, 1U), base + 1U, base + 4U)
    let times = store.push(Binary(plus, b, 2U), base + 1U, base + 5U)
    let arguments = store.word(plus)
    ignore(store.word(times))
    let call = store.push(Call(name, arguments, 2U), base, base + 6U)
    let expression = store.push(Unary(5U, call), base, base + 7U)
    let returned = store.push(Unary(6U, times), base + 7U, base + 8U)
    let statements = store.word(expression)
    ignore(store.word(returned))
    let block = store.push(List(7U, statements, 2U), base, base + 9U)
    let parameters = store.word(a)
    ignore(store.word(b))
    ignore(
      store.push(
        Function(name, parameters, 2U, block, 0xffffffffU, 1U, 0U, 0U),
        base,
        base + 10U,
      ),
    )
    let declaration = store.push(Binary(b, number, 3U), base + 10U, base + 14U)
    let declarations = store.word(declaration)
    ignore(store.push(List(8U, declarations, 1U), base + 10U, base + 15U))
  }
  let first = store.word(10U)
  ignore(store.word(12U))
  for group in 1..<groups {
    ignore(store.word((group * 13 + 10).reinterpret_as_uint()))
    ignore(store.word((group * 13 + 12).reinterpret_as_uint()))
  }
  ignore(
    store.push(
      List(9U, first, (groups * 2).reinterpret_as_uint()),
      0U,
      (groups * 16).reinterpret_as_uint(),
    ),
  )
}

///|
/// Mix all logical fields; arithmetic wraps intentionally for the checksum.
fn mix(hash : UInt64, word : UInt32) -> UInt64 {
  (hash ^ word.to_uint64()) * 0x100000001b3UL
}

///|
/// Hash list contents so physical extras offsets do not affect equivalence.
fn[T : Store] mix_list(
  store : T,
  hash : UInt64,
  start : UInt32,
  len : UInt32,
) -> UInt64 {
  let first = start.reinterpret_as_int()
  for i in 0..<len.reinterpret_as_int(); hash = mix(hash, len) {
    continue mix(hash, store.word_at(first + i))
  } nobreak {
    hash
  }
}

///|
/// Consume the full logical graph including lists and complex fields.
fn[T : Store] fingerprint(store : T, spans : Bool) -> UInt64 {
  let mut hash = 0xcbf29ce484222325UL
  for index in 0..<store.count() {
    let node = store.read(index)
    match node.data {
      Text(kind, start, end) => hash = mix(mix(mix(hash, kind), start), end)
      Binary(left, right, operator) =>
        hash = mix(mix(mix(mix(hash, 3U), left), right), operator)
      Unary(kind, child) => hash = mix(mix(hash, kind), child)
      List(kind, start, len) =>
        hash = mix_list(store, mix(hash, kind), start, len)
      Call(callee, start, len) =>
        hash = mix_list(store, mix(mix(hash, 4U), callee), start, len)
      Function(name, start, len, body, return_type, flags, types, type_len) => {
        hash = mix_list(store, mix(mix(hash, 10U), name), start, len)
        hash = mix(mix(mix(hash, body), return_type), flags)
        hash = mix_list(store, hash, types, type_len)
      }
    }
    if spans {
      hash = mix(mix(hash, node.start), node.end)
    }
  }
  hash
}
