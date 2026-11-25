///|
test "printer rejects recovered regexp patterns while valid raw literals round trip" {
  for bytes in [b"/a{2,1}/u;", b"/[a--]/v;", b"/[^\\q{ab}]/v;"] {
    let result = @parser.parse(source(bytes), lang=JavaScript)
    assert_true(result.has_errors())
    result.tree.validate()
    assert_true(
      try {
        ignore(@codegen.print(result.tree))
        false
      } catch {
        @ast.AstError::InvalidPayload => true
        _ => false
      },
    )
  }
  let original = @parser.parse(
    source(b"const r=/[[a-z]--[aeiou]]/v;let s=/(?<x>a)|(?<x>b)/;"),
    lang=JavaScript,
  )
  assert_false(original.has_errors())
  for compact in [false, true] {
    let bytes = @codegen.print(original.tree, compact~)
    let round_trip = @parser.parse(source(bytes), lang=JavaScript)
    assert_false(round_trip.has_errors())
    assert_eq(@codegen.print(round_trip.tree, compact~), bytes)
  }
}
