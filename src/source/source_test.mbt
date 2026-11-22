///|
/// Require a constructed fixture value.
fn[T] some(value : T?) -> T raise {
  match value {
    Some(value) => value
    None => fail("fixture construction failed")
  }
}

///|
/// Construct a source with a stable fixture file ID.
fn source(bytes : BytesView) -> @source.SourceText raise {
  @source.SourceText(bytes, file_id=some(@source.FileId::from_index(7)))
}

///|
test "file identities reject negative indices and permit zero" {
  assert_true(@source.FileId::from_index(-1) is None)
  assert_eq(some(@source.FileId::from_index(0)).raw(), 0U)
  assert_eq(some(@source.FileId::from_index(0x7fffffff)).raw(), 0x7fffffffU)
}

///|
test "generation advances without wrapping" {
  let initial = @source.Generation::from_raw(0UL)
  assert_eq(some(initial.next()).raw(), 1UL)
  assert_true(@source.Generation::from_raw(0xffffffffffffffffUL).next() is None)
}

///|
test "span rejects reversed and negative bounds before computing length" {
  let reversed : @source.Span = { start: 2, end: 1, }
  let negative : @source.Span = { start: -1, end: 2, }
  assert_false(reversed.is_valid())
  assert_true(reversed.length() is None)
  assert_false(negative.is_valid())
  assert_true(negative.length() is None)
  let largest : @source.Span = { start: 0, end: 0x7fffffff, }
  assert_eq(largest.length(), Some(0x7fffffff))
}

///|
test "subview offsets stay relative to the source view" {
  let backing = b"__abc__"
  let text = source(backing[2:5])
  assert_eq(text.length(), 3)
  assert_eq(text.bytes().start_offset(), 2)
  assert_eq(text.bytes().data().length(), backing.length())
  let view = some(text.slice(some(text.span(0, 3))))
  assert_eq(view, b"abc"[:])
  assert_eq(view.start_offset(), 2)
}

///|
test "bounds are checked against the view rather than its larger backing" {
  let text = source(b"__abc__"[2:5])
  assert_true(text.span(-1, 0) is None)
  assert_true(text.span(0, 4) is None)
  assert_true(text.span(2, 1) is None)
  assert_true(text.slice({ start: 0, end: 4, }) is None)
  assert_true(text.slice({ start: -1, end: 1, }) is None)
}

///|
test "empty spans are valid at EOF and for an empty source" {
  let text = source(b"abc"[:])
  assert_eq(some(text.span(3, 3)).length(), Some(0))
  assert_eq(some(text.slice({ start: 3, end: 3, })).length(), 0)
  let empty = source(b""[:])
  assert_eq(empty.length(), 0)
  assert_eq(some(empty.slice(some(empty.span(0, 0)))).length(), 0)
  assert_true(empty.span(0, 1) is None)
}

///|
test "revision keeps the old snapshot and replaces only the new bytes" {
  let old = source(b"old"[:])
  let next = some(old.revise(b"replacement"[:]))
  assert_eq(old.bytes(), b"old"[:])
  assert_eq(old.generation().raw(), 0UL)
  assert_eq(next.bytes(), b"replacement"[:])
  assert_eq(next.file_id(), old.file_id())
  assert_eq(next.generation().raw(), 1UL)
}

///|
test "revision exhaustion does not publish a wrapped snapshot" {
  let text = @source.SourceText(
    b"stable"[:],
    file_id=some(@source.FileId::from_index(7)),
    generation=@source.Generation::from_raw(0xffffffffffffffffUL),
  )
  assert_true(text.revise(b"new"[:]) is None)
  assert_eq(text.bytes(), b"stable"[:])
  assert_eq(text.generation().raw(), 0xffffffffffffffffUL)
}
