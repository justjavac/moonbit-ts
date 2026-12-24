///|
#warnings("-alert_experimental")
test "all 256 bytes in all lanes match ten scalar safe-region predicates" {
  let regions : Array[AsciiRegion] = [
    Identifier,
    Whitespace,
    SingleString,
    DoubleString,
    LineComment,
    BlockComment,
    JsxName,
    SingleJsxAttribute,
    DoubleJsxAttribute,
    JsxText,
  ]
  for region in regions {
    for value in 0..<256 {
      for lane in 0..<16 {
        let bytes = FixedArray::make(16, b'a')
        bytes[lane] = value.to_byte()
        let actual = ascii_mask(region, @simd.v128_load(bytes, 0))
        let mut expected = 0
        for i in 0..<16 {
          if ascii_accepts(region, bytes[i]) {
            expected = expected | (1 << i)
          }
        }
        assert_eq(actual, expected)
      }
    }
  }
}

///|
test "vector prefix respects nonaligned starts declared ends all tails and non-ASCII frontiers" {
  let regions : Array[AsciiRegion] = [
    Identifier,
    Whitespace,
    SingleString,
    DoubleString,
    LineComment,
    BlockComment,
    JsxName,
    SingleJsxAttribute,
    DoubleJsxAttribute,
    JsxText,
  ]
  for region in regions {
    let byte = if region == Whitespace { b' ' } else { b'a' }
    for start in 0..<32 {
      for length in 0..<64 {
        let bytes = FixedArray::make(start + length + 17, byte)
        bytes[start + length] = b'\xff'
        assert_eq(
          ascii_vector(region, bytes, start, start + length),
          start + length,
        )
        assert_eq(
          ascii_vector(region, bytes, start, bytes.length()),
          start + length,
        )
        for stop in 0..<length {
          bytes[start + stop] = b'\x80'
          assert_eq(
            ascii_vector(region, bytes, start, start + length),
            start + stop,
          )
          bytes[start + stop] = byte
        }
      }
    }
  }
}

///|
test "SIMD cache copies exactly the source view once and is independent of rewind semantics" {
  let buffer = @buffer.Buffer()
  buffer.write_bytesview(b"ignored:")
  buffer.write_bytesview(Bytes::from_array(FixedArray::make(8192, b'a')[:]))
  buffer.write_bytesview(b";:ignored")
  let owner = buffer.to_bytes()
  let source = @source.SourceText(
    owner[8:8201],
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let scanner = Scanner(source, bulk=Simd, tokens=true)
  assert_eq(scanner.simd_prepared_bytes(), 0)
  let checkpoint = scanner.checkpoint()
  let token = scanner.next()
  assert_eq(token.span, { start: 0, end: 8192, })
  assert_eq(scanner.simd_prepared_bytes(), 8193)
  let prepared = scanner.simd_bytes.unwrap()
  scanner.rewind(checkpoint)
  assert_eq(scanner.next(), token)
  assert_true(physical_equal(prepared, scanner.simd_bytes.unwrap()))
  assert_eq(scanner.next().kind, Semicolon)
  assert_eq(scanner.next().kind, Eof)
  let short = Scanner(
    @source.SourceText(b"x", file_id=@source.FileId::from_index(0).unwrap()),
    bulk=Simd,
  )
  assert_eq(short.next().kind, Identifier)
  assert_true(short.simd_bytes is None)
}

///|
test "SWAR comment runs agree with the scalar oracle in every lane of a subview" {
  for (region, block) in [(LineComment, false), (BlockComment, true)] {
    for lane in 0..<16 {
      for value in 0..<256 {
        let bytes = FixedArray::make(20, b'a')
        bytes[1 + lane] = value.to_byte()
        bytes[2 + lane] = b'\x0b'
        let owner = Bytes::from_array(bytes[:])
        let view = owner[1:18]
        assert_eq(
          comment_ascii_end(view, 0, block~),
          ascii_scalar(region, view, 0, view.length()),
        )
      }
    }
  }
}
