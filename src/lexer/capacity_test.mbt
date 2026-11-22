///|
test "capacity hints change storage only and disabled tables do not reserve buffers" {
  let source = input(b"/*comment*/\nx=1; y=2;")
  let baseline = @lexer.Scanner(source, tokens=true)
  let reserved = @lexer.Scanner(
    source,
    tokens=true,
    token_capacity=32,
    comment_capacity=8,
  )
  assert_true(reserved.token_capacity() >= 32)
  assert_true(reserved.comment_capacity() >= 8)
  let checkpoint = reserved.checkpoint()
  for ;; {
    let token = baseline.next()
    assert_eq(reserved.next(), token)
    if token.kind == Eof {
      break
    }
  }
  assert_eq(reserved.tokens(), baseline.tokens())
  assert_eq(reserved.comments(), baseline.comments())
  let capacity = reserved.token_capacity()
  reserved.rewind(checkpoint)
  assert_eq(reserved.tokens().length(), 0)
  assert_eq(reserved.token_capacity(), capacity)
  let disabled = @lexer.Scanner(
    source,
    tokens=false,
    comments=Skip,
    token_capacity=1_000_000,
    comment_capacity=1_000_000,
  )
  assert_eq(disabled.token_capacity(), 0)
  assert_eq(disabled.comment_capacity(), 0)
  let negative = @lexer.Scanner(
    source,
    tokens=true,
    token_capacity=-1,
    comment_capacity=-1,
  )
  assert_eq(negative.token_capacity(), 0)
  assert_eq(negative.comment_capacity(), 0)
}
