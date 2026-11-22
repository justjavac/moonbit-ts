///|
test "directive flags retain raw strings and never change the expression child word" {
  let builder = @ast.Builder(source(b"'use strict';'other';"))
  let literal = builder.string_literal({ start: 0, end: 12, })
  let strict = builder.expression_statement(
    literal,
    { start: 0, end: 13, },
    flags=@ast.DIRECTIVE | @ast.USE_STRICT_DIRECTIVE,
  )
  let tree = builder.finish(
    builder.program(builder.statement_list([strict]), { start: 0, end: 21, }),
  )
  assert_eq(tree.data(strict), ExpressionStatement(literal))
  assert_eq(tree.flags(strict), @ast.DIRECTIVE | @ast.USE_STRICT_DIRECTIVE)
  assert_eq(tree.child_at(strict, 0).raw(), 0U)
  tree.validate()
}

///|
test "directive builder rejects missing directive bit nonstrings and false use strict" {
  let builder = @ast.Builder(source(b"'other';x"))
  let span : @source.Span = { start: 0, end: 9, }
  let literal = builder.string_literal({ start: 0, end: 7, })
  let name = builder.identifier({ start: 8, end: 9, })
  expect_error(
    () => {
      ignore(
        builder.expression_statement(
          literal,
          span,
          flags=@ast.USE_STRICT_DIRECTIVE,
        ),
      )
    },
    InvalidPayload,
  )
  expect_error(
    () => ignore(builder.expression_statement(name, span, flags=@ast.DIRECTIVE)),
    InvalidPayload,
  )
  expect_error(
    () => {
      ignore(
        builder.expression_statement(
          literal,
          span,
          flags=@ast.DIRECTIVE | @ast.USE_STRICT_DIRECTIVE,
        ),
      )
    },
    InvalidPayload,
  )
  let statement = builder.expression_statement(name, span)
  let tree = builder.finish(
    builder.program(builder.statement_list([statement]), span),
  )
  assert_eq(tree.node_count(), 4)
  tree.validate()
}
