///|
/// Require a constructed fixture value.
fn[T] some(value : T?) -> T raise {
  match value {
    Some(value) => value
    None => fail("fixture construction failed")
  }
}

///|
test "node zero is valid and distinct from the absent-child sentinel" {
  let zero = some(@ast.NodeId::from_index(0))
  assert_eq(zero.raw(), 0U)
  assert_true(zero.raw() != @ast.NULL_NODE)
  assert_true(@ast.NodeId::from_index(-1) is None)
  assert_true(@ast.NodeId::from_raw(@ast.NULL_NODE) is None)
  assert_true(@ast.NodeId::from_raw(0x80000000U) is None)
}

///|
test "strided offsets reject overflow and nonpositive strides" {
  let zero = some(@ast.NodeId::from_index(0))
  assert_eq(zero.word_offset(4), Some(0))
  assert_true(zero.word_offset(0) is None)
  assert_true(zero.word_offset(-1) is None)
  let largest = some(@ast.NodeId::from_raw(0x7fffffffU))
  assert_eq(largest.word_offset(1), Some(0x7fffffff))
  assert_true(largest.word_offset(4) is None)
  let last_four_word_offset = some(@ast.NodeId::from_index(0x1fffffff))
  assert_eq(last_four_word_offset.word_offset(4), Some(0x7ffffffc))
}

///|
test "ranges permit empty tables and empty ranges at table end" {
  let empty = some(@ast.IndexRange::checked(0, 0, 0))
  assert_eq(empty.start(), 0)
  assert_eq(empty.end(), 0)
  assert_true(empty.fits(0))
  let eof = some(@ast.IndexRange::checked(3, 0, 3))
  assert_eq(eof.start(), 3)
  assert_eq(eof.length(), 0)
  assert_eq(eof.end(), 3)
  assert_true(eof.fits(3))
}

///|
test "ranges reject negative and out-of-table bounds" {
  assert_true(@ast.IndexRange::checked(-1, 0, 3) is None)
  assert_true(@ast.IndexRange::checked(0, -1, 3) is None)
  assert_true(@ast.IndexRange::checked(0, 0, -1) is None)
  assert_true(@ast.IndexRange::checked(4, 0, 3) is None)
  assert_true(@ast.IndexRange::checked(2, 2, 3) is None)
}

///|
test "range arithmetic remains safe near the signed limit" {
  assert_true(@ast.IndexRange::checked(1, 0x7fffffff, 0x7fffffff) is None)
  let eof = some(@ast.IndexRange::checked(0x7fffffff, 0, 0x7fffffff))
  assert_eq(eof.end(), 0x7fffffff)
  assert_false(eof.fits(-1))
  assert_false(eof.fits(0x7ffffffe))
  let last = some(@ast.IndexRange::checked(0x7ffffffe, 1, 0x7fffffff))
  assert_eq(last.end(), 0x7fffffff)
}

///|
test "node references identify the owning file revision" {
  let file = some(@source.FileId::from_index(7))
  let original = @source.SourceText(b"one"[:], file_id=file)
  let revised = some(original.revise(b"two"[:]))
  let other = @source.SourceText(
    b"one"[:],
    file_id=some(@source.FileId::from_index(8)),
  )
  let node = some(@ast.NodeId::from_index(0))
  let reference = @ast.NodeRef(original, node)
  assert_true(reference.belongs_to(original))
  assert_false(reference.belongs_to(revised))
  assert_false(reference.belongs_to(other))
  assert_eq(reference.node_id(), node)
}
