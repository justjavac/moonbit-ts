///|
test "diagnosed programs reject printing even when each stored child is structurally valid" {
  let cases : Array[(Bytes, @parser.SourceType)] = [
    (b"function f(a,a){'use strict';}", Script),
    (b"async function f(a,a){'use strict';}", Script),
    (b"function eval(){'use strict';}", Script),
    (b"f(1;", Script),
    (b"if (ok { debugger; }", Script),
    (b"let x=1 let y=2;", Script),
    (b"{}/*", Script),
    (b"077;", Module),
    (b"return 1;", Module),
    (b"await x;", Script),
  ]
  for (bytes, source_type) in cases {
    let source = @source.SourceText(
      bytes,
      file_id=@source.FileId::from_index(71).unwrap(),
    )
    for preserve_parens in [false, true] {
      for collect in [false, true] {
        let result = @parser.parse(
          source,
          lang=JavaScript,
          source_type~,
          preserve_parens~,
          comments=if collect { @lexer.CommentPolicy::Collect } else { Skip },
          tokens=collect,
        )
        assert_true(result.has_errors(), msg="\{Repr(bytes)}")
        result.tree.validate()
        for compact in [false, true] {
          try
            @codegen.print(result.tree, comments=result.comments(), compact~)
          catch {
            @ast.AstError::InvalidPayload => ()
            error => fail("unexpected rejection \{Repr(error)}")
          } noraise {
            output =>
              fail(
                "diagnosed source printed: \{Repr(bytes)} -> \{Repr(output)}",
              )
          }
        }
        assert_eq(
          result.tree.flags(result.tree.root()) & @ast.RECOVERED,
          @ast.RECOVERED,
        )
      }
    }
  }
}

///|
test "empty resource failure roots reject printing while real empty programs still print" {
  let source = @source.SourceText(
    b"const x=1;",
    file_id=@source.FileId::from_index(72).unwrap(),
  )
  for
    result in [
      @parser.parse(source, lang=JavaScript, max_nodes=0),
      @parser.parse(source, lang=JavaScript, max_nodes=2),
      @parser.parse(source, lang=JavaScript, max_work=0),
      @parser.parse(source, lang=JavaScript, max_depth=0),
    ] {
    assert_true(result.has_errors())
    assert_eq(result.tree.node_count(), 1)
    assert_eq(result.tree.child_count(result.tree.root()), 0)
    result.tree.validate()
    try @codegen.print(result.tree) catch {
      @ast.AstError::InvalidPayload => ()
      error => fail("unexpected rejection \{Repr(error)}")
    } noraise {
      output => fail("resource failure printed: \{Repr(output)}")
    }
  }
  let empty = @parser.parse(source.revise(b"").unwrap(), lang=JavaScript)
  assert_false(empty.has_errors())
  assert_eq(empty.tree.flags(empty.tree.root()), 0U)
  assert_eq(@codegen.print(empty.tree), b"")
}
