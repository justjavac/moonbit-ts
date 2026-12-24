///|
test "NodeKind from_id covers all schema IDs and rejects out of range" {
  assert_true(NodeKind::from_id(0U) is None)
  assert_true(
    NodeKind::from_id(NODE_KIND_COUNT.reinterpret_as_uint() + 1U) is None,
  )
  assert_true(NodeKind::from_id(0xffffU) is None)
  for i in 1..<=NODE_KIND_COUNT {
    let id = i.reinterpret_as_uint()
    guard NodeKind::from_id(id) is Some(kind) else {
      fail("expected kind at schema ID \{id}")
    }
    assert_eq(kind.id(), id)
  }
}

///|
test "payload_range bounds match checked IndexRange without allocating Option" {
  let extras : Array[UInt32] = [0U, 1U, 2U, 3U, 4U]
  for total_start in 0..<=6 {
    for total_len in 0..<=6 {
      let start = total_start.reinterpret_as_uint()
      let len = total_len.reinterpret_as_uint()
      let expected = IndexRange::checked(
        total_start,
        total_len,
        extras.length(),
      )
      if expected is Some(range) {
        let got = payload_range(extras, start, len)
        assert_eq(got.start(), range.start())
        assert_eq(got.length(), range.length())
      } else {
        let mut raised = false
        ignore(payload_range(extras, start, len)) catch {
          AstError::InvalidRange => raised = true
          _ => ()
        }
        assert_true(raised)
      }
    }
  }
  // extreme UInt32 bit patterns must be rejected (reinterpret negative)
  for bits in [0x80000000U, 0xffffffffU, 0x7fffffffU] {
    let mut raised = false
    ignore(payload_range(extras, bits, 1U)) catch {
      AstError::InvalidRange => raised = true
      _ => ()
    }
    assert_true(raised)
  }
}
