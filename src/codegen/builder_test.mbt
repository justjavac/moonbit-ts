///|
fn expect_print_error(tree : @ast.Tree) -> Unit raise {
  try @codegen.print(tree) catch {
    @ast.AstError::InvalidPayload => ()
    _ => fail("unexpected builder print error")
  } noraise {
    _ => fail("invalid builder graph was printed")
  }
}

///|
test "builder expression grouping is printed even without source parentheses" {
  for mode in 0..<3 {
    let builder = @ast.Builder(source(b"a b c"))
    let a = builder.identifier({ start: 0, end: 1, })
    let b = builder.identifier({ start: 2, end: 3, })
    let c = builder.identifier({ start: 4, end: 5, })
    let span : @source.Span = { start: 0, end: 5, }
    let expression = match mode {
      0 => builder.binary(builder.binary(a, b, Add, span), c, Multiply, span)
      1 => builder.binary(a, builder.assignment(b, c, span), Add, span)
      _ =>
        builder.binary(a, builder.binary(b, c, Subtract, span), Subtract, span)
    }
    let statement = builder.expression_statement(expression, span)
    let root = builder.program(builder.list([statement]), span)
    let tree = builder.finish(root)
    tree.validate()
    let expected : Bytes = match mode {
      0 => b"(a + b) * c;\n"
      1 => b"a + (b = c);\n"
      _ => b"a - (b - c);\n"
    }
    assert_eq(@codegen.print(tree), expected)
    assert_false(@parser.parse(source(expected), lang=JavaScript).has_errors())
  }
}

///|
test "printer rejects invalid builder expression and declaration roles" {
  for mode in 0..<5 {
    let builder = @ast.Builder(source(b"x 1"))
    let span : @source.Span = { start: 0, end: 3, }
    let x = builder.identifier({ start: 0, end: 1, })
    let number = builder.number({ start: 2, end: 3, })
    let statement = match mode {
      0 =>
        builder.expression_statement(builder.assignment(number, x, span), span)
      1 =>
        builder.variables(
          Const,
          builder.list([builder.declarator(x, None, span)]),
          span,
        )
      2 =>
        builder.variables(
          Var,
          builder.list([builder.declarator(number, Some(x), span)]),
          span,
        )
      3 => builder.variables(Var, builder.list([x]), span)
      _ => builder.variables(Var, builder.list([]), span)
    }
    let root = builder.program(builder.list([statement]), span)
    let tree = builder.finish(root)
    tree.validate()
    expect_print_error(tree)
  }
}

///|
test "function flags are emitted and incompatible prototype roles fail explicitly" {
  for mode in 0..<5 {
    let builder = @ast.Builder(source(b"f 1"))
    let span : @source.Span = { start: 0, end: 3, }
    let name = builder.identifier({ start: 0, end: 1, })
    let number = builder.number({ start: 2, end: 3, })
    let body = builder.block(builder.list([]), span)
    let function = builder.function_declaration(
      if mode == 1 {
        None
      } else if mode == 2 {
        Some(number)
      } else {
        Some(name)
      },
      builder.list(if mode == 3 { [number] } else { [] }),
      body,
      span,
      flags=@ast.ASYNC | @ast.GENERATOR,
      type_parameters=builder.list(if mode == 4 { [name] } else { [] }),
    )
    let root = builder.program(builder.list([function]), span)
    let tree = builder.finish(root)
    tree.validate()
    if mode == 0 {
      assert_eq(@codegen.print(tree), b"async function* f() {\n}\n")
    } else {
      expect_print_error(tree)
    }
  }
}

///|
test "print checks nesting budgets and caller-supplied comment spans" {
  let result = @parser.parse(source(b"/*a*/x+1;/*b*/"), lang=JavaScript)
  for (output, depth) in [(-1, 5), (100, 0), (100, 1)] {
    try @codegen.print(result.tree, max_output=output, max_depth=depth) catch {
      @ast.AstError::CapacityLimit => ()
      _ => fail("unexpected budget error")
    } noraise {
      _ => fail("invalid print budget was ignored")
    }
  }
  assert_eq(result.comments().length(), 2)
  let comments = [result.comments()[1], result.comments()[0]]
  try @codegen.print(result.tree, comments~) catch {
    @ast.AstError::InvalidSpan(_) => ()
    _ => fail("unexpected comment order error")
  } noraise {
    _ => fail("out-of-order comments were accepted")
  }
  let bad : @lexer.Comment = { kind: Block, span: { start: 0, end: 999, }, }
  try @codegen.print(result.tree, comments=[bad]) catch {
    @ast.AstError::InvalidSpan(span) => assert_eq(span, bad.span)
    _ => fail("unexpected comment span error")
  } noraise {
    _ => fail("out-of-source comment was emitted")
  }
}
