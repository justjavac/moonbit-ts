///|
test "literal flags are owned values with kind-specific allowed bits" {
  let input = source(b"1 '\\1' x")
  let builder = @ast.Builder(input)
  let number = builder.number(
    { start: 0, end: 1, },
    flags=@ast.LEGACY_OCTAL_NUMBER,
  )
  let text = builder.string_literal(
    { start: 2, end: 6, },
    flags=@ast.LEGACY_OCTAL_STRING_ESCAPE,
  )
  expect_error(
    () => {
      ignore(
        builder.identifier(
          { start: 7, end: 8, },
          flags=@ast.LEGACY_OCTAL_NUMBER,
        ),
      )
    },
    InvalidFlags(16U),
  )
  expect_error(
    () => {
      ignore(
        builder.number(
          { start: 0, end: 1, },
          flags=@ast.LEGACY_OCTAL_STRING_ESCAPE,
        ),
      )
    },
    InvalidFlags(64U),
  )
  let root = builder.program(builder.list([number, text]), {
    start: 0,
    end: input.length(),
  })
  let tree = builder.finish(root)
  tree.validate()
  assert_eq(tree.flags(number), 16U)
  assert_eq(tree.flags(text), 64U)
}
