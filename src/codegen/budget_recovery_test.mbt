///|
test "recoverable error nodes fail printing while the owning AST remains readable" {
  for
    bytes in [
      b"a?b.:c;", b"a.;", b"f(,);", b"[...];", b"({x:});", b"`${}`;", b"new;", b"a+=;",
    ] {
    let result = @parser.parse(source(bytes), lang=JavaScript)
    assert_true(result.has_errors())
    result.tree.validate()
    try @codegen.print(result.tree) catch {
      @ast.AstError::InvalidPayload => ()
      _ => fail("unexpected recovered-tree print error")
    } noraise {
      _ => fail("recovery tree printed successfully")
    }
    assert_eq(result.source().bytes(), bytes)
    result.tree.validate()
  }
}

///|
test "output and recursion limits discard failed emission without changing the AST" {
  let text = StringBuilder()
  text.write_string("a")
  for _ in 0..<128 {
    text.write_string("+b")
  }
  text.write_string(";")
  let result = @parser.parse(
    source(@utf8.encode(text.to_string())),
    lang=JavaScript,
  )
  assert_false(result.has_errors())
  let expected = @codegen.print(result.tree, compact=true)
  try @codegen.print(result.tree, max_output=1) catch {
    @ast.AstError::CapacityLimit => ()
    _ => fail("unexpected output limit error")
  } noraise {
    _ => fail("output limit ignored")
  }
  try @codegen.print(result.tree, max_depth=4) catch {
    @ast.AstError::CapacityLimit => ()
    _ => fail("unexpected depth limit error")
  } noraise {
    _ => fail("printer depth limit ignored")
  }
  assert_eq(@codegen.print(result.tree, compact=true), expected)
  result.tree.validate()
}
