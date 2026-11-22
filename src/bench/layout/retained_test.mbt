///|
test "isolated memory owner releases and can load another layout" {
  let owner = @layout.Retained()
  assert_true(owner.checksum() is None)
  assert_true(owner.load("typed", 17, 100))
  let expected = owner.checksum()
  assert_true(expected is Some(_))
  assert_false(owner.load("unknown", 17, 100))
  assert_eq(owner.checksum(), expected)
  owner.release()
  assert_true(owner.checksum() is None)
  assert_true(owner.load("soa", 17, 0))
  assert_eq(owner.checksum(), expected)
  owner.release()
  assert_true(owner.load("interleaved", 17, 200))
  assert_eq(owner.checksum(), expected)
}
