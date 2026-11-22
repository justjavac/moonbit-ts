///|
test "printing an omitted-parenthesis let member preserves statement lookahead legality" {
  let source = @source.SourceText(
    b"(let)[x];",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let original = @parser.parse(
    source,
    lang=JavaScript,
    source_type=Script,
    preserve_parens=false,
  )
  assert_false(original.has_errors())
  for compact in [false, true] {
    let output = @codegen.print(original.tree, compact~)
    let again = @parser.parse(
      source.revise(output).unwrap(),
      lang=JavaScript,
      source_type=Script,
      preserve_parens=false,
    )
    assert_false(
      again.has_errors(),
      msg="printer emitted an ambiguous let [ statement prefix",
    )
    assert_postfix_tree(original.tree, again.tree)
  }
}

///|
test "declarations and let-reference prefixes round trip every edge role and optional link" {
  let cases = [
    b"var let=0;let=1;let.x;", b"let a,b=0,c=(d,e);", b"const x=a?b:c,y=tag`x${d,e}`;",
    b"(let)[x]=y;", b"(let)[x].y?.(z);", b"(let)[x]++;", b"(let)[x]+y;", b"(let)[x]?y:z;",
    b"(let)[x],y;", b"(let)[x]`tag`;", b"l\\u0065t[x];", b"let?.[x];", b"let.x[y];",
    b"new let[x];", b"!(let)[x];", b"var x=let[y];", b"function f(){return let[x];}",
  ]
  for bytes in cases {
    let source = @source.SourceText(
      bytes,
      file_id=@source.FileId::from_index(0).unwrap(),
    )
    let original = @parser.parse(
      source,
      lang=JavaScript,
      source_type=Script,
      preserve_parens=false,
    )
    assert_false(original.has_errors())
    for compact in [false, true] {
      let output = @codegen.print(original.tree, compact~)
      let again = @parser.parse(
        source.revise(output).unwrap(),
        lang=JavaScript,
        source_type=Script,
        preserve_parens=false,
      )
      assert_false(again.has_errors())
      assert_postfix_tree(original.tree, again.tree)
      for index in 0..<original.tree.node_count() {
        let id = @ast.NodeId::from_index(index).unwrap()
        match original.tree.data(id) {
          Identifier(_) =>
            assert_eq(
              again.tree.identifier_role(id),
              original.tree.identifier_role(id),
            )
          VariableStatement(kind, _) => {
            guard again.tree.data(id) is VariableStatement(actual, _) else {
              fail("variable kind changed")
            }
            assert_eq(actual, kind)
          }
          UpdateExpression(_, operator, prefix) => {
            guard again.tree.data(id)
              is UpdateExpression(_, actual, actual_prefix) else {
              fail("update fields changed")
            }
            assert_eq(actual, operator)
            assert_eq(actual_prefix, prefix)
          }
          _ => ()
        }
      }
      assert_eq(@codegen.print(again.tree, compact~), output)
    }
  }
}

///|
test "explicit parenthesis mode retains the existing let and object postfix grouping" {
  for
    bytes in [
      b"(let)[x];", b"({a:x}).y;", b"({})()", b"({})`x`;", b"(let?.x)[y];",
    ] {
    let source = @source.SourceText(
      bytes,
      file_id=@source.FileId::from_index(0).unwrap(),
    )
    let original = @parser.parse(source, lang=JavaScript, source_type=Script)
    assert_false(original.has_errors())
    for compact in [false, true] {
      let output = @codegen.print(original.tree, compact~)
      let again = @parser.parse(
        source.revise(output).unwrap(),
        lang=JavaScript,
        source_type=Script,
      )
      assert_false(again.has_errors())
      assert_postfix_tree(original.tree, again.tree)
      assert_eq(@codegen.print(again.tree, compact~), output)
    }
  }
}
