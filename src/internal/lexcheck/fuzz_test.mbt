///|
test "deterministic grammar composition has independent token spans flags and values" {
  for seed in [1U, 0x5eed1234U, 0xdeadbeefU] {
    for index in 0..<128 {
      let fixture = @lexcheck.generated_fixture(seed, index)
      assert_eq(fixture.bytes, @lexcheck.generated_fixture(seed, index).bytes)
      if @lexcheck.verify_fixture(fixture, peek=index % 2 == 0) is Some(failure) {
        fail("\{failure.check}: \{failure.detail}")
      }
    }
  }
}

///|
test "raw-byte mutation preserves lexical goals transactions retention and progress" {
  for seed in [1U, 0x5eed1234U, 0xdeadbeefU] {
    for index in 0..<512 {
      let bytes = @lexcheck.mutated_bytes(seed, index)
      if @lexcheck.verify_raw(bytes, seed ^ index.reinterpret_as_uint())
        is Some(failure) {
        fail(
          "seed \{seed}, case \{index}: \{failure.check}: \{failure.detail}, bytes \{Repr(bytes)}",
        )
      }
    }
  }
}

///|
test "bounded delta debugging preserves failures and honestly reports its byte-deletion limit" {
  let fails = fn(bytes : BytesView) {
    for index in 0..<=(bytes.length() - 3) {
      if bytes[index:index + 3] == b"BUG"[:] {
        return true
      }
    }
    false
  }
  let result = @lexcheck.minimize(b"abcBUGxyz", fails)
  assert_eq(result.bytes, b"BUG")
  assert_true(result.one_minimal)
  assert_true(result.attempts <= 512)
  let bounded = @lexcheck.minimize(b"abcBUGxyz", fails, max_attempts=1)
  assert_eq(bounded.bytes, b"abcBUGxyz")
  assert_eq(bounded.attempts, 1)
  assert_false(bounded.one_minimal)
  let valid = @lexcheck.minimize(b"abc", fails)
  assert_eq(valid.bytes, b"abc")
  assert_false(valid.one_minimal)
  let empty = @lexcheck.minimize(b"xx", _ => true)
  assert_eq(empty.bytes, b"")
  assert_true(empty.one_minimal)
}

///|
test "reproducer hex preserves every byte including NUL and malformed UTF-8" {
  let bytes = Bytes::from_array(Array::makei(256, index => index.to_byte()))
  let hex = @lexcheck.hex(bytes)
  assert_eq(hex.length(), 512)
  assert_eq(@lexcheck.unhex(hex), Some(bytes))
  assert_eq(@lexcheck.unhex("00FFc080"), Some(b"\x00\xff\xc0\x80"))
  assert_true(@lexcheck.unhex("0") is None)
  assert_true(@lexcheck.unhex("0g") is None)
  assert_true(@lexcheck.unhex("ff ") is None)
}

///|
test "SIMD complete lexer matches fixed independent traces and source-dominant raw mutations" {
  for fixture in @lexcheck.fixed_fixtures() {
    if @lexcheck.verify_fixture(fixture, peek=true, bulk=Simd) is Some(failure) {
      fail("\{failure.check}: \{failure.detail}")
    }
  }
  for index in 0..<1024 {
    let bytes = @lexcheck.mutated_bytes(0x5eed1234U, index)
    if @lexcheck.verify_raw(
        bytes,
        0x5eed1234U ^ index.reinterpret_as_uint(),
        bulk=Simd,
      )
      is Some(failure) {
      fail("case \{index}: \{failure.check}: \{failure.detail}")
    }
  }
}
