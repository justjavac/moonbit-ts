///|
test "compact native values preserve exact fields and direct fingerprints" {
  for groups in [1, 17, 1024] {
    let compact = Compact(0, 0)
    let typed = Typed(0, 0)
    populate(compact, groups)
    populate(typed, groups)
    for i in 0..<Store::count(typed) {
      assert_eq(normalized(compact, i), normalized(typed, i))
    }
    for spans in [true, false] {
      assert_eq(Store::walk(compact, spans), fingerprint(typed, spans))
    }
    let expected = fingerprint(compact, true)
    let capacity = compact.hot.capacity()
    Store::clear(compact)
    assert_eq(compact.hot.capacity(), capacity)
    populate(compact, groups)
    assert_eq(fingerprint(compact, true), expected)
  }
}
