///|
test "bounded UTF8 decoding handles every single byte and offset before access" {
  for value in 0..<256 {
    let bytes : Bytes = [value.to_byte()]
    let rune = @source.decode_rune(bytes, 0)
    assert_eq(rune.width, 1)
    assert_eq(rune.utf16_width(), 1)
    assert_eq(rune.valid, value < 128)
    assert_eq(
      rune.code,
      if value < 128 {
        value.reinterpret_as_uint()
      } else {
        0xfffdU
      },
    )
    for offset in [-2147483648, -1, 1, 2147483647] {
      let missing = @source.decode_rune(bytes, offset)
      assert_false(missing.valid)
      assert_eq(missing.width, 0)
      assert_eq(missing.utf16_width(), 0)
    }
  }
  assert_eq(@source.decode_rune(b"", 0).width, 0)
}

///|
test "all Unicode scalars match standard UTF8 encoding and UTF16 widths" {
  let mut checked = 0
  for code in 0..<0x110000 {
    guard code.to_char() is Some(char) else { continue }
    let bytes = @utf8.encode(char.to_string())
    let rune = @source.decode_rune(bytes, 0)
    assert_true(rune.valid)
    assert_eq(rune.code, code.reinterpret_as_uint())
    assert_eq(rune.width, bytes.length())
    assert_eq(rune.utf16_width(), char.utf16_len())
    @source.validate_utf8(bytes)
    for end in 1..<bytes.length() {
      let truncated = @source.decode_rune(bytes[:end], 0)
      assert_false(truncated.valid)
      assert_eq(truncated.width, 1)
      let continuation = @source.decode_rune(bytes, end)
      assert_false(continuation.valid)
      assert_eq(continuation.width, 1)
    }
    checked += 1
  }
  assert_eq(checked, 1112064)
}

///|
test "overlong surrogate overflow truncation and malformed continuation fail" {
  let invalid : Array[Bytes] = [
    b"\xc0\x80", b"\xc1\xbf", b"\xe0\x80\x80", b"\xed\xa0\x80", b"\xed\xbf\xbf",
    b"\xf0\x80\x80\x80", b"\xf4\x90\x80\x80", b"\xf5\x80\x80\x80", b"\xff", b"\x80",
    b"\xc2", b"\xe2\x82", b"\xf0\x9f\x98", b"\xc2A", b"\xe2\x82A", b"\xf0\x9f\x98A",
    b"\xe4\xc0\x80", b"\xe4\x80\xc0", b"\xf0\x9f\xc0\x80", b"\xf0\x9f\x98\xff",
  ]
  for bytes in invalid {
    assert_false(@source.decode_rune(bytes, 0).valid)
    assert_eq(@source.decode_rune(bytes, 0).code, 0xfffdU)
    assert_eq(@source.decode_rune(bytes, 0).width, 1)
    try @source.validate_utf8(bytes) catch {
      @source.Utf8Error::InvalidSequence(offset) => assert_eq(offset, 0)
    } noraise {
      _ => fail("expected invalid UTF8")
    }
  }
  let source = @source.SourceText(
    b"abc\xff",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  try source.validate_utf8() catch {
    @source.Utf8Error::InvalidSequence(offset) => assert_eq(offset, 3)
  } noraise {
    _ => fail("expected the first invalid source byte")
  }
  let backing = b"\xffA\xf0\x9f\x98\x80\xff"
  @source.validate_utf8(backing[1:6])
  assert_eq(@source.decode_rune(backing[1:6], 1).code, 0x1f600U)
}

///|
test "UTF-8 validation reports the first bad byte across word and view edges" {
  for offset in 0..<24 {
    let bytes = Bytes::makei(38, index => {
      if index == offset + 3 || index == 33 {
        b'\xff'
      } else {
        b'x'
      }
    })
    try @source.validate_utf8(bytes[3:33]) catch {
      @source.Utf8Error::InvalidSequence(index) => assert_eq(index, offset)
    } noraise {
      _ => fail("expected the first invalid byte inside the view")
    }
  }
  let truncated = b"prefix1234567\xf0\x9f\x98\x80suffix"
  @source.validate_utf8(truncated[6:17])
  try @source.validate_utf8(truncated[6:16]) catch {
    @source.Utf8Error::InvalidSequence(index) => assert_eq(index, 7)
  } noraise {
    _ => fail("expected a truncated sequence at the end of the view")
  }
}
