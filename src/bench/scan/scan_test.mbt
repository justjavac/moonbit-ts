///|
let classes : Array[@scan.Class] = [
  IdentifierContinue,
  HorizontalWhitespace,
  DoubleQuotedString,
  LineComment,
]

///|
test "ASCII classes retain lexical boundaries" {
  for byte in b"abcXYZ09_$" {
    assert_true(@scan.accepts(IdentifierContinue, byte))
  }
  for byte in b" \t\x0b\x0c" {
    assert_true(@scan.accepts(HorizontalWhitespace, byte))
  }
  for byte in b"\"\\\r\n\x00\x1f\x80\xff" {
    assert_false(@scan.accepts(DoubleQuotedString, byte))
  }
  assert_true(@scan.accepts(LineComment, b'\x00'))
  for byte in b"\r\n\x80\xff" {
    assert_false(@scan.accepts(LineComment, byte))
  }
}

///|
#warnings("-alert_experimental")
test "all 256 bytes at all 16 lanes agree with scalar classifications" {
  let bytes = FixedArray::make(16, b'a')
  for class in classes {
    for code in 0..<256 {
      for lane in 0..<16 {
        bytes.fill(if class == HorizontalWhitespace { b' ' } else { b'a' })
        bytes[lane] = code.to_byte()
        let mut expected = 0
        for i in 0..<16 {
          if @scan.accepts(class, bytes[i]) {
            expected = expected | (1 << i)
          }
        }
        assert_eq(@scan.mask(class, @v128.v128_load(bytes, 0)), expected)
        assert_eq(
          @scan.vector_fixed(class, bytes, 0, 16),
          @scan.scalar_fixed(class, bytes, 0, 16),
        )
      }
    }
  }
}

///|
test "unaligned starts and all tails never load past the bounded window" {
  let bytes = FixedArray::make(128, b'a')
  for start in 0..<32 {
    for tail in 0..<16 {
      let end = start + 64 + tail
      bytes.fill(b'a')
      assert_eq(
        @scan.vector_fixed(IdentifierContinue, bytes, start, end),
        Some(end),
      )
      for stop in start..<end {
        bytes[stop] = b'!'
        assert_eq(
          @scan.vector_fixed(IdentifierContinue, bytes, start, end),
          Some(stop),
        )
        bytes[stop] = b'a'
      }
    }
  }
}

///|
test "chunks produce the same stop as a contiguous scan" {
  let bytes = FixedArray::make(131, b'a')
  for stop in 0..<131 {
    bytes.fill(b'a')
    bytes[stop] = b'\x80'
    for width in 1..<33 {
      let actual = for cursor = 0; cursor < bytes.length(); {
        let end = (cursor + width).min(bytes.length())
        let next = @scan.vector_fixed(IdentifierContinue, bytes, cursor, end).unwrap()
        if next < end {
          break next
        }
        continue end
      } nobreak {
        cursor
      }
      assert_eq(actual, stop)
    }
  }
}

///|
test "Unicode, escapes and CRLF fall back before the first special byte" {
  let cases : Array[(Bytes, @scan.Class, Int32)] = [
    (b"abcdefghijklmnop\xe4\xb8\xad", IdentifierContinue, 16),
    (b"abcdefghijklmnop\\u0061", IdentifierContinue, 16),
    (b"abcdefghijklmnop\\n", DoubleQuotedString, 16),
    (b"abcdefghijklmnop\xe2\x80\xa8", LineComment, 16),
    (b"abcdefghijklmnop\r\n", LineComment, 16),
    (b"                \xef\xbb\xbf", HorizontalWhitespace, 16),
  ]
  for item in cases {
    let (bytes, class, expected) = item
    let prepared = bytes[:].to_fixedarray()
    assert_eq(
      @scan.scalar_bytes(class, bytes, 0, bytes.length()),
      Some(expected),
    )
    assert_eq(
      @scan.vector_fixed(class, prepared, 0, prepared.length()),
      Some(expected),
    )
  }
}

///|
test "invalid windows are rejected and zero to fifteen byte windows are safe" {
  let bytes = FixedArray::make(15, b'a')
  assert_true(@scan.vector_fixed(IdentifierContinue, bytes, -1, 15) is None)
  assert_true(@scan.vector_fixed(IdentifierContinue, bytes, 12, 11) is None)
  assert_true(@scan.vector_fixed(IdentifierContinue, bytes, 0, 16) is None)
  for length in 0..<16 {
    assert_eq(
      @scan.vector_fixed(IdentifierContinue, bytes, 0, length),
      Some(length),
    )
  }
  assert_eq(@scan.vector_fixed(IdentifierContinue, bytes, 15, 15), Some(15))
}

///|
test "deterministic random byte blocks agree for every scan class" {
  let bytes = FixedArray::make(1024, b'\x00')
  let mut seed = 0x5eeda11U
  for _ in 0..<128 {
    for i in 0..<bytes.length() {
      seed = seed * 1664525U + 1013904223U
      bytes[i] = (seed >> 24).to_byte()
    }
    for class in classes {
      for start in 0..<32 {
        assert_eq(
          @scan.vector_fixed(class, bytes, start, bytes.length()),
          @scan.scalar_fixed(class, bytes, start, bytes.length()),
        )
      }
    }
  }
}
