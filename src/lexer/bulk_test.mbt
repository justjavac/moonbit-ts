///|
fn bulk_input(
  prefix : BytesView,
  length : Int32,
  byte : Byte,
  suffix : BytesView,
) -> @source.SourceText {
  let buffer = @buffer.Buffer()
  buffer.write_bytesview(prefix)
  buffer.write_bytesview(Bytes::from_array(FixedArray::make(length, byte)[:]))
  buffer.write_bytesview(suffix)
  input(buffer.to_bytes())
}

///|
fn compare_bulk(
  source : @source.SourceText,
  goal : @lexer.LexicalGoal,
) -> Unit raise {
  for comments in [@lexer.CommentPolicy::Collect, Skip] {
    let scalar = @lexer.Scanner(
      source,
      comments~,
      tokens=true,
      html_comments=true,
      bulk=Scalar,
    )
    let simd = @lexer.Scanner(
      source,
      comments~,
      tokens=true,
      html_comments=true,
      bulk=Simd,
    )
    for _ in 0..<=source.length() {
      let expected = scalar.next(goal~)
      let before = simd.position()
      let actual = simd.peek(goal~)
      assert_eq(simd.position(), before)
      assert_eq(simd.peek(), actual)
      assert_eq(simd.next(), expected)
      assert_eq(actual, expected)
      assert_true(actual.is_valid(source))
      if actual.kind == Eof {
        break
      }
    }
    assert_eq(simd.tokens(), scalar.tokens())
    assert_eq(simd.comments(), scalar.comments())
    assert_eq(
      simd.diagnostics().map(d => (d.code.id(), d.span)),
      scalar.diagnostics().map(d => (d.code.id(), d.span)),
    )
    assert_eq(scalar.simd_prepared_bytes(), 0)
    assert_true(
      simd.simd_prepared_bytes() == 0 ||
      simd.simd_prepared_bytes() == source.length(),
    )
  }
}

///|
test "complete scalar and SIMD scanners agree around long-run thresholds quotes entities UTF-8 and EOF" {
  for
    length in [
      0, 1, 15, 16, 17, 31, 32, 64, 511, 512, 513, 527, 528, 1023, 1024, 8192,
    ] {
    let cases : Array[(@source.SourceText, @lexer.LexicalGoal)] = [
      (bulk_input(b"x", length, b'a', b"\\u0061\xe4\xb8\xad;\xff"), Div),
      (bulk_input(b"", length, b' ', b"\xc2\xa0\r\nlet x"), Div),
      (bulk_input(b"'", length, b'a', b"\\uD800\\\r\nb'\xff"), Div),
      (bulk_input(b"\"", length, b'a', b"\xf0\x9f\x98\x80\\x41\"\xff"), Div),
      (bulk_input(b"//", length, b'a', b"\xff\xe2\x80\xa8x"), Div),
      (bulk_input(b"/*", length, b'a', b"\xff\r\n*/x"), Div),
      (bulk_input(b"x", length, b'a', b"-x\xe4\xb8\xad >"), JsxTag),
      (bulk_input(b"\"", length, b'a', b"&amp;\\n\r\n\xff\""), JsxAttribute),
      (bulk_input(b"'", length, b'a', b"&#x1F600;'"), JsxAttribute),
      (bulk_input(b"", length, b'a', b"&amp;\xff<x>{y}"), JsxText),
    ]
    for (source, goal) in cases {
      compare_bulk(source, goal)
    }
  }
}

///|
test "ASCII string scans stop at every special byte lane inside a source view" {
  for lane in 0..<8 {
    let ascii = Bytes::from_array(FixedArray::make(8 + lane, b'a')[:])
    for
      suffix in [
        b"';nextName", b"\\'';nextName", b"\rnextName", b"\nnextName", b"\xe2\x80\xa8';nextName",
        b"\xf0\x9f\x98\x80';nextName", b"\xff';nextName", b"\xf0\x9f", b"",
      ] {
      let source = b"'" + ascii + suffix
      let raw = b"prefix" + source + b"'sentinel"
      compare_bulk(input(raw[6:6 + source.length()]), Div)
    }
  }
}

///|
test "every byte following a SIMD-sized run preserves lexical specials and diagnostic recovery" {
  for value in 0..<256 {
    let suffix = Bytes::from_array([value.to_byte(), b'"', b'<', b'{'])
    for
      (prefix, byte, goal) in [
        (b"x", b'a', @lexer.LexicalGoal::Div),
        (b"", b' ', Div),
        (b"\"", b'a', Div),
        (b"//", b'a', Div),
        (b"/*", b'a', Div),
        (b"x", b'a', JsxTag),
        (b"\"", b'a', JsxAttribute),
        (b"", b'a', JsxText),
      ] {
      compare_bulk(bulk_input(prefix, 1024, byte, suffix), goal)
    }
  }
}
