///|
/// Expand list offsets into values for exact logical equivalence assertions.
fn[T : Store] normalized(store : T, index : Int32) -> Array[UInt32] {
  let node = store.read(index)
  let result : Array[UInt32] = []
  let list = (start : UInt32, len : UInt32) => {
    result.push(len)
    for i in 0..<len.reinterpret_as_int() {
      result.push(store.word_at(start.reinterpret_as_int() + i))
    }
  }
  match node.data {
    Text(kind, start, end) => {
      result.push(kind)
      result.push(start)
      result.push(end)
    }
    Binary(left, right, operator) => {
      result.push(3U)
      result.push(left)
      result.push(right)
      result.push(operator)
    }
    Unary(kind, child) => {
      result.push(kind)
      result.push(child)
    }
    List(kind, start, len) => {
      result.push(kind)
      list(start, len)
    }
    Call(callee, start, len) => {
      result.push(4U)
      result.push(callee)
      list(start, len)
    }
    Function(name, start, len, body, return_type, flags, types, type_len) => {
      result.push(10U)
      result.push(name)
      list(start, len)
      result.push(body)
      result.push(return_type)
      result.push(flags)
      list(types, type_len)
    }
  }
  result.push(node.start)
  result.push(node.end)
  result
}

///|
test "three layouts have identical nodes, lists, spans and fingerprints" {
  for groups in [1, 17, 1024] {
    let typed = Typed(0, 0)
    let soa = Soa(0, 0)
    let interleaved = Interleaved(0, 0)
    populate(typed, groups)
    populate(soa, groups)
    populate(interleaved, groups)
    assert_eq(Store::count(typed), groups * 13 + 1)
    assert_eq(typed.extras.length(), groups * 9)
    assert_eq(soa.extras.length(), groups * 17)
    for i in 0..<Store::count(typed) {
      assert_eq(normalized(typed, i), normalized(soa, i))
      assert_eq(normalized(typed, i), normalized(interleaved, i))
    }
    assert_eq(fingerprint(typed, true), fingerprint(soa, true))
    assert_eq(fingerprint(typed, false), fingerprint(interleaved, false))
    for spans in [false, true] {
      let expected = fingerprint(typed, spans)
      assert_eq(Store::walk(typed, spans), expected)
      assert_eq(Store::walk(soa, spans), expected)
      assert_eq(Store::walk(interleaved, spans), expected)
    }
    assert_eq(normalized(typed, 10), [
      10U, 0U, 2U, 1U, 2U, 9U, 0xffffffffU, 1U, 0U, 0U, 10U,
    ])
  }
}

///|
test "clear retains capacity and rebuilding preserves the exact graph" {
  let typed = Typed(222, 153)
  let soa = Soa(222, 289)
  let interleaved = Interleaved(222, 289)
  populate(typed, 17)
  populate(soa, 17)
  populate(interleaved, 17)
  let expected = fingerprint(typed, true)
  Store::clear(typed)
  Store::clear(soa)
  Store::clear(interleaved)
  assert_eq(Store::count(typed), 0)
  assert_eq(Store::count(soa), 0)
  assert_eq(Store::count(interleaved), 0)
  assert_eq(typed.nodes.capacity(), 222)
  assert_eq(interleaved.hot.capacity(), 888)
  populate(typed, 17)
  populate(soa, 17)
  populate(interleaved, 17)
  assert_eq(fingerprint(typed, true), expected)
  assert_eq(fingerprint(soa, true), expected)
  assert_eq(fingerprint(interleaved, true), expected)
}

///|
test "push capacity accounting matches every observed growth" {
  for initial in [0, 1, 5, 8, 37, 128] {
    let values : Array[UInt32] = Array(capacity=initial)
    let mut growths = 0
    let mut copied = 0UL
    for i in 0..<1025 {
      let old = values.capacity()
      let length = values.length()
      values.push(i.reinterpret_as_uint())
      if values.capacity() != old {
        growths += 1
        copied += length.to_uint64() * 4UL
      }
      let report = buffer_report(
        "values",
        values.length(),
        initial,
        values.capacity(),
        4,
      )
      assert_eq(report.growths, growths)
      assert_eq(report.copied_payload_bytes, copied)
    }
  }
}

///|
test "layout experiment rejects invalid input before allocation" {
  assert_true(run("unknown", 1, 100, 1) is None)
  assert_true(run("typed", 0, 100, 1) is None)
  assert_true(run("typed", 100001, 100, 1) is None)
  assert_true(run("typed", 1, 101, 1) is None)
  assert_true(run("typed", 1, 100, 0) is None)
}
