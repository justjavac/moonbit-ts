///|
test "compact operator boundaries do not merge distinct plus minus or word tokens" {
  let cases : Array[(Bytes, Bytes)] = [
    (b"+ +a;", b"+ +a;"),
    (b"- -a;", b"- -a;"),
    (b"a + +b;", b"a+ +b;"),
    (b"a - -b;", b"a- -b;"),
    (b"a++ + b;", b"a++ +b;"),
    (b"a-- - b;", b"a-- -b;"),
    (b"a + ++b;", b"a+ ++b;"),
    (b"a - --b;", b"a- --b;"),
    (b"a+++b;", b"a++ +b;"),
    (b"a---b;", b"a-- -b;"),
    (b"typeof typeof a;", b"typeof typeof a;"),
    (b"a in b;", b"a in b;"),
    (b"a instanceof b;", b"a instanceof b;"),
    (b"a / /x/;", b"a/ /x/;"),
  ]
  for (bytes, expected) in cases {
    let original = @parser.parse(
      source(bytes),
      lang=JavaScript,
      source_type=Script,
    )
    assert_false(original.has_errors())
    let output = @codegen.print(original.tree, compact=true)
    assert_eq(output, expected)
    let again = @parser.parse(
      source(output),
      lang=JavaScript,
      source_type=Script,
    )
    assert_false(again.has_errors())
    assert_eq(again.tree.node_count(), original.tree.node_count())
  }
}

///|
test "printer restores power and nullish grammar grouping after paren nodes are omitted" {
  for
    bytes in [
      b"(-a)**b;", b"(a**b)**c;", b"a**(-b);", b"-(a+b);", b"(a??b)||c;", b"a??(b||c);",
      b"(a&&b)??c;", b"a&&(b??c);", b"(typeof a)**b;", b"a**b**c;",
    ] {
    for compact in [false, true] {
      let original = @parser.parse(
        source(bytes),
        lang=JavaScript,
        preserve_parens=false,
      )
      assert_false(original.has_errors())
      let output = @codegen.print(original.tree, compact~)
      let again = @parser.parse(
        source(output),
        lang=JavaScript,
        preserve_parens=false,
      )
      assert_false(again.has_errors())
      again.tree.validate()
      assert_eq(again.tree.node_count(), original.tree.node_count())
      assert_eq(@codegen.print(again.tree, compact~), output)
    }
  }
}

///|
test "all infix pairs have stable parser printer fixed points in both whitespace modes" {
  let operators = [
    "+", "-", "*", "/", "%", "**", "==", "!=", "===", "!==", "<", "<=", ">", ">=",
    "|", "^", "&", "<<", ">>", ">>>", "in", "instanceof", "&&", "||", "??",
  ]
  let mut checked = 0
  for first in operators {
    for second in operators {
      if (first == "??" && second is ("&&" | "||")) ||
        (second == "??" && first is ("&&" | "||")) {
        continue
      }
      for compact in [false, true] {
        let original = @parser.parse(
          source(@utf8.encode("a \{first} b \{second} c;")),
          lang=JavaScript,
          preserve_parens=false,
        )
        assert_false(original.has_errors())
        let output = @codegen.print(original.tree, compact~)
        let again = @parser.parse(
          source(output),
          lang=JavaScript,
          preserve_parens=false,
        )
        assert_false(again.has_errors())
        assert_eq(again.tree.node_count(), original.tree.node_count())
        assert_eq(@codegen.print(again.tree, compact~), output)
        checked += 1
      }
    }
  }
  assert_eq(checked, 1242)
}

///|
test "update nodes with nonsimple builder targets fail before emitting success" {
  let builder = @ast.Builder(source(b"1"))
  let number = builder.number({ start: 0, end: 1, })
  let update = builder.update(number, Increment, { start: 0, end: 1, })
  let statement = builder.expression_statement(update, { start: 0, end: 1, })
  let root = builder.program(builder.list([statement]), { start: 0, end: 1, })
  let tree = builder.finish(root)
  tree.validate()
  try @codegen.print(tree) catch {
    @ast.AstError::InvalidPayload => ()
    _ => fail("unexpected update print error")
  } noraise {
    _ => fail("invalid update target printed")
  }
}
