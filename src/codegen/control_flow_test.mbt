///|
test "control printer preserves NoIn Of lookahead optional fields and both parenthesis modes" {
  let cases = [
    b"if(a)if(b)c;else d;else e;", b"while(a){let b=0;}", b"do{}while(a)b;", b"do while(a)b;while(c);",
    b"do do b;while(a);while(c);", b"for(;;);", b"for(i=0;i<n;i++);", b"for((a in b);;);",
    b"for(a?b in c:d;;);", b"for((a in b)?c:d;;);", b"for(var x=(a in b),y=(c in d);x;x++);",
    b"for(var x=(a in b) in obj);", b"for((let).x of values);", b"for((async) of values);",
    b"for(l\\u0065t.x of values);", b"for(x in a,b);", b"for(x of (a,b));", b"for(const x of values){x;}",
    b"for(let of of values);", b"for((obj?.x).y of values);",
  ]
  for bytes in cases {
    let source = @source.SourceText(
      bytes,
      file_id=@source.FileId::from_index(0).unwrap(),
    )
    for preserve_parens in [false, true] {
      let original = @parser.parse(
        source,
        lang=JavaScript,
        source_type=Script,
        preserve_parens~,
      )
      assert_false(original.has_errors())
      for compact in [false, true] {
        let output = @codegen.print(original.tree, compact~)
        let again = @parser.parse(
          source.revise(output).unwrap(),
          lang=JavaScript,
          source_type=Script,
          preserve_parens~,
        )
        assert_false(again.has_errors())
        assert_postfix_tree(original.tree, again.tree)
        for index in 0..<original.tree.node_count() {
          let id = @ast.NodeId::from_index(index).unwrap()
          if original.tree.kind(id)
            is (IfStatement
            | WhileStatement
            | DoWhileStatement
            | ForStatement
            | ForInStatement
            | ForOfStatement) {
            assert_eq(again.tree.data(id), original.tree.data(id))
          }
        }
        assert_eq(@codegen.print(again.tree, compact~), output)
      }
    }
  }
}

///|
test "builder control tails cannot capture the outer alternate during printing" {
  let wrappers : Array[@ast.NodeKind] = [
    IfStatement,
    WhileStatement,
    ForStatement,
    ForInStatement,
    ForOfStatement,
    DoWhileStatement,
  ]
  for kind in wrappers {
    let source = @source.SourceText(
      b"a b c d",
      file_id=@source.FileId::from_index(0).unwrap(),
    )
    let builder = @ast.Builder(source)
    let span : @source.Span = { start: 0, end: 7, }
    let a = builder.identifier({ start: 0, end: 1, })
    let b = builder.identifier({ start: 2, end: 3, })
    let c = builder.identifier({ start: 4, end: 5, })
    let d = builder.identifier({ start: 6, end: 7, })
    let c = builder.expression_statement(c, span)
    let d = builder.expression_statement(d, span)
    let inner = builder.if_statement(b, c, None, span)
    let consequent = match kind {
      IfStatement => inner
      WhileStatement => builder.while_statement(a, inner, span)
      ForStatement => builder.for_statement(None, None, None, inner, span)
      ForInStatement => builder.for_in_statement(a, b, inner, span)
      ForOfStatement => builder.for_of_statement(a, b, inner, span)
      DoWhileStatement => builder.do_while_statement(inner, a, span)
      _ => fail("invalid wrapper")
    }
    let outer = builder.if_statement(a, consequent, Some(d), span)
    let tree = builder.finish(
      builder.program(builder.statement_list([outer]), span),
    )
    for compact in [false, true] {
      let output = @codegen.print(tree, compact~)
      let result = @parser.parse(
        source.revise(output).unwrap(),
        lang=JavaScript,
      )
      assert_false(result.has_errors())
      guard result.tree.data(result.tree.child_at(result.tree.root(), 0))
        is IfStatement(_, body, Some(alternate)) else {
        fail("outer alternate was captured")
      }
      assert_eq(
        result.tree.raw_text(result.tree.child_at(alternate, 0)),
        b"d"[:],
      )
      assert_eq(
        result.tree.kind(body),
        if kind == DoWhileStatement {
          DoWhileStatement
        } else {
          Block
        },
      )
      result.tree.validate()
    }
  }
}

///|
test "const for binding prints without initializer while classic const and malformed in of heads fail" {
  let source = @source.SourceText(
    b"x;",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  for classic in [false, true] {
    let builder = @ast.Builder(source)
    let span : @source.Span = { start: 0, end: 2, }
    let name = builder.identifier({ start: 0, end: 1, }, role=Binding)
    let declarator = builder.declarator(name, None, span)
    let declaration = builder.variables(Const, builder.list([declarator]), span)
    let body = builder.empty_statement({ start: 1, end: 2, })
    let loop_node = if classic {
      builder.for_statement(Some(declaration), None, None, body, span)
    } else {
      builder.for_of_statement(declaration, name, body, span)
    }
    let tree = builder.finish(
      builder.program(builder.statement_list([loop_node]), span),
    )
    if classic {
      try @codegen.print(tree) catch {
        InvalidPayload => ()
        _ => fail("unexpected printer error")
      } noraise {
        _ => fail("classic const without initializer was printed")
      }
    } else {
      let output = @codegen.print(tree, compact=true)
      assert_eq(output, b"for(const x of x);")
      assert_false(
        @parser.parse(source.revise(output).unwrap(), lang=JavaScript).has_errors(),
      )
    }
  }
}
