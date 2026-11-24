///|
test "regexp every hex byte endpoint pair follows numeric range order" {
  let digits = b"0123456789ABCDEF"
  let mut cases = 0
  for left in 0..<256 {
    for right in 0..<256 {
      let pattern = Bytes::from_array([
        b'[',
        b'\\',
        b'x',
        digits[left >> 4],
        digits[left & 15],
        b'-',
        b'\\',
        b'x',
        digits[right >> 4],
        digits[right & 15],
        b']',
      ])
      let source = @source.SourceText(
        pattern,
        file_id=@source.FileId::from_index(0).unwrap(),
      )
      for flags in [0U, 32U] {
        let result = @regexp.validate(
          @regexp.RegExpInput(
            source,
            { start: 0, end: source.length(), },
            flags~,
          ),
          max_work=1000,
          max_depth=2,
          max_captures=0,
        )
        let expected : @regexp.RegExpStatus = if left <= right {
          Valid
        } else {
          Invalid
        }
        assert_eq(
          result.status(),
          expected,
          msg="range \{left}..\{right} flags=\{flags}",
        )
        if left > right {
          assert_eq(
            result.diagnostics()[0].code,
            @regexp.RegExpCode::InvalidRange,
          )
          assert_eq(result.diagnostics()[0].span, { start: 1, end: 10, })
        }
        assert_true(result.work() <= 1000)
        cases += 1
      }
    }
  }
  assert_eq(cases, 131072)
  println(
    "regexp-basic generated-hex-range-pairs=65536 mode-observations=131072",
  )
}

///|
test "regexp source errors cover every isolated nonascii byte before grammar errors" {
  for value in 128..<256 {
    let source = @source.SourceText(
      Bytes::from_array([b'x', b'*', value.to_byte(), b')']),
      file_id=@source.FileId::from_index(0).unwrap(),
    )
    for flags in [0U, 32U, 64U] {
      let result = @regexp.validate(
        @regexp.RegExpInput(source, { start: 1, end: 4, }, flags~),
        max_work=1000,
        max_depth=2,
        max_captures=0,
      )
      assert_eq(result.status(), @regexp.RegExpStatus::Invalid)
      assert_eq(result.diagnostics()[0].code, @regexp.RegExpCode::InvalidUtf8)
      assert_eq(result.diagnostics()[0].span, { start: 2, end: 3, })
      assert_true(result.work() > 0 && result.work() <= 1000)
    }
  }
  println(
    "regexp-basic isolated-invalid-UTF8=128 mode-observations=384 source-priority=1",
  )
}
