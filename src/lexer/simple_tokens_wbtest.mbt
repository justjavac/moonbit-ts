///|
test "SWAR identifier stops match the scalar classifier in every lane" {
  for lane in 0..<8 {
    for value in 0..<256 {
      let shift = lane * 8
      let byte = value.to_byte()
      let word = (
          0x615f24307a553941UL & (0xffffffffffffffffUL ^ (0xffUL << shift))
        ) |
        (value.to_uint64() << shift)
      assert_eq(
        identifier_stops(word),
        if identifier_byte(byte) {
          0UL
        } else {
          0x80UL << shift
        },
      )
    }
  }
}

///|
test "plain token path matches the retained scanner on UTF-8 subviews and fallback trivia" {
  let padding = Bytes::from_array(FixedArray::make(1024, b' ')[:])
  let cases = [
    b"  const $a_98AbCd0____: number = value >= 4;\n  next<Thing>();\r\n.",
    b"  return\t \\u0061longidentifier;\n abcdefg\xcf\x80mmmm;longname\xff;",
    b"#! /usr/bin/env node\n\n  (a) /* \xff */ + //. comment\n  z",
    b"  <!-- comment\n  X\n  --> \xff\n  y ",
    b"   ??=?.!=>===<<=>>>=$name\n 1.2... .42",
    b"\n" + padding + b"y",
  ]
  for prefix in cases {
    let bytes = prefix + padding
    let wrapped = b"xx" + bytes + b"tail"
    let source = @source.SourceText(
      wrapped[2:2 + bytes.length()],
      file_id=@source.FileId::from_index(0).unwrap(),
    )
    for html_comments in [false, true] {
      let fast = Scanner(source, comments=Skip, html_comments~)
      let reference = Scanner(
        source,
        comments=Collect,
        tokens=true,
        html_comments~,
      )
      assert_true(fast.simple_tokens)
      assert_false(reference.simple_tokens)
      for step in 0..<=bytes.length() {
        let wanted = reference.next()
        if (step & 1) == 0 {
          let start = fast.position()
          assert_eq(fast.peek(), wanted)
          assert_eq(fast.position(), start)
        }
        assert_eq(fast.next(), wanted)
        assert_eq(fast.scanned_bytes(), reference.scanned_bytes())
        assert_eq(fast.position(), reference.position())
        if wanted.kind is Eof {
          break
        }
      }
      assert_eq(
        fast.diagnostics().map(d => (d.code.id(), d.span)),
        reference.diagnostics().map(d => (d.code.id(), d.span)),
      )
      assert_eq(fast.simd_prepared_bytes(), 0)
    }
  }
}

///|
test "retained fast tokens are replaced on JSX replay and restored on rewind" {
  let padding = Bytes::from_array(FixedArray::make(1024, b' ')[:])
  let source = @source.SourceText(
    b"\n  title<" + padding,
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let fast = Scanner(source, comments=Skip, tokens=true)
  assert_true(fast.simple_tokens)
  let reference = Scanner(source, comments=Collect, tokens=true)
  let fast_mark = fast.checkpoint()
  let slow_mark = reference.checkpoint()
  assert_eq(fast.peek(), reference.peek())
  assert_eq(fast.tokens(), reference.tokens())
  assert_eq(fast.peek(goal=JsxText), reference.peek(goal=JsxText))
  assert_eq(fast.next(), reference.next())
  assert_eq(fast.tokens(), reference.tokens())
  assert_eq(fast.scanned_bytes(), reference.scanned_bytes())
  fast.rewind(fast_mark)
  reference.rewind(slow_mark)
  assert_eq(fast.tokens(), reference.tokens())
  assert_eq(fast.next(), reference.next())
  assert_eq(fast.tokens(), reference.tokens())
  assert_eq(fast.scanned_bytes(), reference.scanned_bytes())
}

///|
test "a retained fast type closer replaces only its own token" {
  let padding = Bytes::from_array(FixedArray::make(1024, b' ')[:])
  let source = @source.SourceText(
    b"name >>= suffix" + padding,
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let scanner = Scanner(source, comments=Skip, tokens=true)
  assert_true(scanner.simple_tokens)
  let name = scanner.next()
  let compound = scanner.next()
  let checkpoint = scanner.checkpoint_current(compound)
  let close = scanner.rescan_type_close(compound).unwrap()
  let suffix = scanner.next()
  assert_eq(close.kind, GreaterThan)
  assert_eq(suffix.kind, GreaterThanEquals)
  assert_eq(scanner.tokens(), [name, close, suffix][:])
  scanner.rewind(checkpoint)
  assert_eq(scanner.tokens(), [name, compound][:])
}
