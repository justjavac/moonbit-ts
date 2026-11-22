///|
test "clause printer preserves typed fields all jump labels and both output modes" {
  let cases : Array[(Bytes, @parser.SourceType)] = [
    (b"switch(x){}", Module),
    (b"switch(x){case a,b:let y=1;break;default:;case 2:debugger;}", Module),
    (b"L:M:while(x){continue L;break M;}", Module),
    (b"L:{break L;}", Module),
    (b"\\u0061:for(;;)continue a;", Module),
    (b"try{x;}catch(e){throw e;}finally{debugger;}", Module),
    (b"try{}catch{}", Module),
    (b"try{}finally{}", Module),
    (b"with(obj)if(x)y;else z;", Script),
    (b"let:while(x)continue let;", Script),
    (b"while(x){function f(){while(y)break;return x;}continue;}", Module),
    (b"function f(){return\nx;}", Module),
    (b"throw a,b;", Module),
    (b"while(x){break\nL;}", Module),
    (b"L:do continue L;while(x);", Module),
  ]
  for (bytes, source_type) in cases {
    let source = @source.SourceText(
      bytes,
      file_id=@source.FileId::from_index(0).unwrap(),
    )
    for preserve_parens in [false, true] {
      let original = @parser.parse(
        source,
        lang=JavaScript,
        source_type~,
        preserve_parens~,
      )
      assert_false(original.has_errors())
      for compact in [false, true] {
        let output = @codegen.print(original.tree, compact~)
        let again = @parser.parse(
          source.revise(output).unwrap(),
          lang=JavaScript,
          source_type~,
          preserve_parens~,
        )
        assert_false(again.has_errors(), msg="\{Repr(output)}")
        assert_postfix_tree(original.tree, again.tree)
        for index in 0..<original.tree.node_count() {
          let id = @ast.NodeId::from_index(index).unwrap()
          if original.tree.kind(id).id() >= 42U {
            assert_eq(again.tree.data(id), original.tree.data(id))
          }
        }
        assert_eq(@codegen.print(again.tree, compact~), output)
      }
    }
  }
}

///|
test "clause comments remain ordered and do not change throw return or label grammar" {
  let bytes = b"/*s*/switch(x){/*a*/case 0:/*b*/break;/*d*/default:debugger;}try/*t*/{x;}/*c*/catch(e){throw/*arg*/e;}/*f*/finally{/*z*/debugger;}L:/*l*/while(x)break/*target*/L;"
  let source = @source.SourceText(
    bytes,
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let original = @parser.parse(source, lang=JavaScript, tokens=true)
  assert_false(original.has_errors())
  for compact in [false, true] {
    let output = @codegen.print(
      original.tree,
      comments=original.comments(),
      compact~,
    )
    let again = @parser.parse(source.revise(output).unwrap(), lang=JavaScript)
    assert_false(again.has_errors(), msg="\{Repr(output)}")
    assert_postfix_tree(original.tree, again.tree)
    assert_eq(again.comments().length(), original.comments().length())
    for index in 0..<original.comments().length() {
      assert_eq(
        again.source().slice(again.comments()[index].span).unwrap(),
        original.source().slice(original.comments()[index].span).unwrap(),
      )
    }
    assert_eq(
      @codegen.print(again.tree, comments=again.comments(), compact~),
      output,
    )
  }
}

///|
test "builder labeled and with tails protect the outer alternate" {
  for use_label in [false, true] {
    let source = @source.SourceText(
      b"a b c L",
      file_id=@source.FileId::from_index(0).unwrap(),
    )
    let builder = @ast.Builder(source)
    let span : @source.Span = { start: 0, end: 7, }
    let a = builder.identifier({ start: 0, end: 1, })
    let b = builder.identifier({ start: 2, end: 3, })
    let c = builder.identifier({ start: 4, end: 5, })
    let label = builder.identifier({ start: 6, end: 7, }, role=Name)
    let body = builder.expression_statement(b, span)
    let alternate = builder.expression_statement(c, span)
    let inner = builder.if_statement(a, body, None, span)
    let consequent = if use_label {
      builder.labeled_statement(label, inner, span)
    } else {
      builder.with_statement(a, inner, span)
    }
    let outer = builder.if_statement(a, consequent, Some(alternate), span)
    let tree = builder.finish(
      builder.program(builder.statement_list([outer]), span),
    )
    for compact in [false, true] {
      let output = @codegen.print(tree, compact~)
      let result = @parser.parse(
        source.revise(output).unwrap(),
        lang=JavaScript,
        source_type=Script,
      )
      assert_false(result.has_errors())
      guard result.tree.data(result.tree.child_at(result.tree.root(), 0))
        is IfStatement(_, body, Some(alternate)) else {
        fail("outer alternate was stolen")
      }
      assert_eq(result.tree.kind(body), Block)
      assert_eq(
        result.tree.raw_text(result.tree.child_at(alternate, 0)),
        b"c"[:],
      )
    }
  }
}

///|
test "new clause recovery remains unprintable and retains the owning source" {
  for
    bytes in [b"try{}", b"try catch(e){}", b"throw;", b"switch(x){case:break;}"] {
    let source = @source.SourceText(
      bytes,
      file_id=@source.FileId::from_index(0).unwrap(),
    )
    let result = @parser.parse(source, lang=JavaScript)
    assert_true(result.has_errors())
    try @codegen.print(result.tree) catch {
      InvalidPayload => ()
      _ => fail("unexpected recovery print error")
    } noraise {
      _ => fail("a recovery clause was printed as valid syntax")
    }
    result.tree.validate()
    assert_eq(result.source().bytes(), bytes[:])
  }
}
