///|
test "native shared operator metadata preserves power grouping and word separators" {
  for mode in 0..<4 {
    let builder = @ast.Builder(source(b"a b c"))
    let a = builder.identifier({ start: 0, end: 1, })
    let b = builder.identifier({ start: 2, end: 3, })
    let c = builder.identifier({ start: 4, end: 5, })
    let whole : @source.Span = { start: 0, end: 5, }
    let expression = match mode {
      0 =>
        builder.binary(
          builder.binary(a, b, Exponent, whole),
          c,
          Exponent,
          whole,
        )
      1 =>
        builder.binary(
          a,
          builder.binary(b, c, Exponent, whole),
          Exponent,
          whole,
        )
      2 => builder.binary(a, b, In, whole)
      _ => builder.assignment(a, b, whole, operator=AddAssign)
    }
    let root = builder.program(
      builder.list([builder.expression_statement(expression, whole)]),
      whole,
    )
    let tree = builder.finish(root)
    tree.validate()
    let pretty : Bytes = match mode {
      0 => b"(a ** b) ** c;\n"
      1 => b"a ** b ** c;\n"
      2 => b"a in b;\n"
      _ => b"a += b;\n"
    }
    let compact : Bytes = match mode {
      0 => b"(a**b)**c;"
      1 => b"a**b**c;"
      2 => b"a in b;"
      _ => b"a+=b;"
    }
    assert_eq(@codegen.print(tree), pretty)
    assert_eq(@codegen.print(tree, compact=true), compact)
  }
}
