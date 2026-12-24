///|
test "scalar arrow cache retains collisions and remains bounded after growing" {
  let bytes = @utf8.encode("a".repeat(9000))
  let context = {
    ..statement_context(bytes, source_type=Script),
    max_scratch: 1_000_000,
    max_steps: 1000000,
  }
  for offset in 0..<4096 {
    context.reject_arrow({ offset, context: 0U, })
  }
  for offset in [0, 1, 128, 1024, 2048, 4095] {
    assert_true(context.arrow_rejected({ offset, context: 0U, }))
    assert_false(context.arrow_rejected({ offset, context: 1U, }))
  }
  let count = context.arrow_rejection_count
  context.reject_arrow({ offset: 4096, context: 0U, })
  assert_eq(context.arrow_rejection_count, count)
  assert_true(context.rejected_arrows.unwrap().length() <= 8192)
  assert_false(context.arrow_rejected({ offset: 4096, context: 0U, }))
  assert_true(context.arrow_rejected({ offset: 0, context: 0U, }))
  let checkpoint = context.checkpoint()
  context.advance()
  context.rewind(checkpoint)
  assert_true(context.arrow_rejected({ offset: 2048, context: 0U, }))
}
