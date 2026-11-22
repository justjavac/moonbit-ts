///|
test "conditional and comma printer restores required grouping at every grammar boundary" {
  let cases : Array[(Bytes, Bytes)] = [
    (b"a?b:c?d:e;", b"a?b:c?d:e;"),
    (b"(a?b:c)?d:e;", b"(a?b:c)?d:e;"),
    (b"a?(b,c):d;", b"a?(b,c):d;"),
    (b"a?b:(c,d);", b"a?b:(c,d);"),
    (b"(a,b)?c:d;", b"(a,b)?c:d;"),
    (b"a,(b,c);", b"a,(b,c);"),
    (b"(a,b),c;", b"(a,b),c;"),
    (b"(a?b:c).x;", b"(a?b:c).x;"),
    (b"(a,b)(c);", b"(a,b)(c);"),
    (b"new (a?b:c)(d);", b"new (a?b:c)(d);"),
    (b"(a,b)``;", b"(a,b)``;"),
    (b"f((a,b),c=d);", b"f((a,b),c=d);"),
    (b"a? .1 : .2;", b"a?.1:.2;"),
    (b"a? /x/ : /y/;", b"a?/x/:/y/;"),
    (b"a /= /x/;", b"a/=/x/;"),
    (b"a**= - -b;", b"a**=- -b;"),
    (b"({x:a?b:c}),d;", b"({x:a?b:c},d);"),
    (b"({x:a})?b:c;", b"({x:a}?b:c);"),
    (b"(a=b)?c:d;", b"(a=b)?c:d;"),
    (b"a?b=c:d=e;", b"a?b=c:d=e;"),
    (b"var x=a,y=(b,c),z=d?e:f;", b"var x=a,y=(b,c),z=d?e:f;"),
    (b"tag`h${a,b=c?d:e}t`;", b"tag`h${a,b=c?d:e}t`;"),
    (b"import((a,b),{x:c=d});", b"import((a,b),{x:c=d});"),
  ]
  for (bytes, expected) in cases {
    let original = @parser.parse(
      source(bytes),
      lang=JavaScript,
      preserve_parens=false,
    )
    assert_false(original.has_errors())
    for compact in [false, true] {
      let output = @codegen.print(original.tree, compact~)
      if compact {
        assert_eq(output, expected)
      }
      let again = @parser.parse(
        source(output),
        lang=JavaScript,
        preserve_parens=false,
      )
      assert_false(again.has_errors())
      assert_postfix_tree(original.tree, again.tree)
      assert_eq(@codegen.print(again.tree, compact~), output)
    }
  }
}

///|
test "generated assignment and conditional combinations retain every operator and edge" {
  let operators = [
    "=", "+=", "-=", "*=", "/=", "%=", "**=", "|=", "^=", "&=", "<<=", ">>=", ">>>=",
    "||=", "&&=", "??=",
  ]
  let mut checked = 0
  for first in operators {
    for second in operators {
      let cases = [
        "a \{first} b \{second} c;",
        "a?b \{first} c:d \{second} e;",
        "a \{first} b?c:d \{second} e;",
        "a,b \{first} c?d:e \{second} f,g;",
        "f(a \{first} b,(c,d?e \{second} f:g));",
      ]
      for text in cases {
        let original = @parser.parse(
          source(@utf8.encode(text)),
          lang=JavaScript,
          preserve_parens=false,
        )
        assert_false(original.has_errors())
        for compact in [false, true] {
          let output = @codegen.print(original.tree, compact~)
          let again = @parser.parse(
            source(output),
            lang=JavaScript,
            preserve_parens=false,
          )
          assert_false(again.has_errors())
          assert_postfix_tree(original.tree, again.tree)
          assert_eq(@codegen.print(again.tree, compact~), output)
          checked += 1
        }
      }
    }
  }
  assert_eq(checked, 2560)
}

///|
test "every compound assignment uses the same simple target printer domain" {
  let operators : Array[@ast.Operator] = [
    Assign,
    AddAssign,
    SubtractAssign,
    MultiplyAssign,
    DivideAssign,
    ModuloAssign,
    ExponentAssign,
    BitwiseOrAssign,
    BitwiseXorAssign,
    BitwiseAndAssign,
    ShiftLeftAssign,
    ShiftRightAssign,
    ShiftUnsignedAssign,
    LogicalOrAssign,
    LogicalAndAssign,
    NullishAssign,
  ]
  for operator in operators {
    let builder = @ast.Builder(source(b"1 a"))
    let span : @source.Span = { start: 0, end: 3, }
    let number = builder.number({ start: 0, end: 1, })
    let name = builder.identifier({ start: 2, end: 3, })
    let assignment = builder.assignment(number, name, span, operator~)
    let statement = builder.expression_statement(assignment, span)
    let root = builder.program(builder.list([statement]), span)
    let tree = builder.finish(root)
    tree.validate()
    try @codegen.print(tree) catch {
      @ast.AstError::InvalidPayload => ()
      _ => fail("unexpected invalid-target print failure")
    } noraise {
      _ => fail("invalid target printed")
    }
  }
}

///|
test "conditional and sequence comments remain parseable in compact and pretty output" {
  let original = @parser.parse(
    source(b"a/*test*/?b//yes\n:c/*no*/,d;"),
    lang=JavaScript,
    preserve_parens=false,
  )
  assert_false(original.has_errors())
  assert_eq(original.comments().length(), 3)
  for compact in [false, true] {
    let output = @codegen.print(
      original.tree,
      comments=original.comments(),
      compact~,
    )
    let again = @parser.parse(
      source(output),
      lang=JavaScript,
      preserve_parens=false,
    )
    assert_false(again.has_errors())
    assert_eq(again.comments().length(), 3)
    assert_postfix_tree(original.tree, again.tree)
  }
}
