///|
test "ordinary nested covers parse once and rejected async defaults stay bounded" {
  for depth in [16, 32, 64] {
    for is_async in [false, true] {
      let text = StringBuilder()
      if is_async {
        text.write_string("async(p0=")
      }
      for index in (if is_async { 1 } else { 0 })..<depth {
        text.write_string("(p\{index}=")
      }
      text.write_string("value")
      for _ in 0..<depth {
        text.write_string(")")
      }
      let bytes = @utf8.encode(text.to_string())
      let context = {
        ..statement_context(bytes, source_type=Script, max_depth=512),
        max_scratch: 1_000_000,
        max_steps: 1000000,
      }
      let expression = context.expression(1)
      assert_eq(context.current.kind, Eof)
      assert_true(context.diagnostics.is_empty())
      assert_eq(context.depth, 0)
      assert_true(
        context.steps <= bytes.length() * 24,
        msg="depth=\{depth} bytes=\{bytes.length()} work=\{context.steps}",
      )
      println(
        "cover-work depth=\{depth} async=\{is_async} bytes=\{bytes.length()} steps=\{context.steps}",
      )
      context.builder
      .finish(
        context.builder.program(context.builder.list([expression.id]), {
          start: 0,
          end: bytes.length(),
        }),
      )
      .validate()
      if is_async {
        assert_true(context.rejected_arrows is Some(_))
      }
    }
  }
}
