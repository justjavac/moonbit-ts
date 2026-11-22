///|
test "collection printer retains elisions object roles and statement grouping" {
  let cases : Array[(Bytes, Bytes)] = [
    (b"[];", b"[];"),
    (b"[,];", b"[,];"),
    (b"[,,];", b"[,,];"),
    (b"[a,];", b"[a];"),
    (b"[a,,];", b"[a,,];"),
    (b"[...a,,b,];", b"[...a,,b];"),
    (b"[[a],[],[,]];", b"[[a],[],[,]];"),
    (b"({});", b"({});"),
    (b"({a:1});", b"({a:1});"),
    (b"({a,});", b"({a});"),
    (b"({[x]:y,...z});", b"({[x]:y,...z});"),
    (b"({a:1}).x;", b"({a:1}).x;"),
    (b"({a:1})+b;", b"({a:1}+b);"),
    (b"a+({b:1});", b"a+{b:1};"),
    (b"!({a:1});", b"!{a:1};"),
    (b"[{a:[]},{b:{c:1}}];", b"[{a:[]},{b:{c:1}}];"),
    (b"f({a:1},[,],...args);", b"f({a:1},[,],...args);"),
    (b"import('x',{with:{type:'json'}});", b"import('x',{with:{type:'json'}});"),
    (b"({\\u0061});", b"({\\u0061});"),
  ]
  for (bytes, expected) in cases {
    let original = @parser.parse(
      source(bytes),
      lang=JavaScript,
      preserve_parens=false,
    )
    assert_false(original.has_errors())
    for compact in [true, false] {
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
test "builder shorthand cannot silently omit a different referenced value" {
  let builder = @ast.Builder(source(b"a b"))
  let span : @source.Span = { start: 0, end: 3, }
  let a = builder.identifier({ start: 0, end: 1, }, role=Name)
  let b = builder.identifier({ start: 2, end: 3, })
  let property = builder.property(a, b, span, shorthand=true)
  let object_node = builder.object_expression(builder.list([property]), span)
  let statement = builder.expression_statement(object_node, span)
  let root = builder.program(builder.list([statement]), span)
  expect_print_error(builder.finish(root))
}

///|
test "collection triples keep properties holes and edges through both output modes" {
  let mut checked = 0
  for
    choices in [
      ["a", "...b", "", "[c]"],
      ["a:x", "b", "[c]:d", "...obj", "'s':1"],
    ] {
    let count = choices.length()
    for code in 0..<(count * count * count) {
      let mut digits = code
      let parts : Array[String] = []
      for _ in 0..<3 {
        parts.push(choices[digits % count])
        digits /= count
      }
      let text = if count == 4 {
        "[" + parts.join(",") + (if parts[2] == "" { "," } else { "" }) + "];"
      } else {
        "({" + parts.join(",") + "});"
      }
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
  assert_eq(checked, 378)
}
