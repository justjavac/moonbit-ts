///|
test "local jump legality distinguishes iteration switch and plain labels" {
  let cases : Array[(Bytes, Bool)] = [
    (b"while(x){break;continue;}", true),
    (b"do{continue;}while(x);", true),
    (b"for(;;){continue;}", true),
    (b"for(x in obj)break;", true),
    (b"for(x of xs)continue;", true),
    (b"switch(x){case 0:break;}", true),
    (b"L:{break L;}", true),
    (b"L:M:while(x){continue L;continue M;}", true),
    (b"L:for(;;)continue L;", true),
    (b"L:do continue L;while(x);", true),
    (b"while(x){switch(y){case 0:continue;}}", true),
    (b"L:{while(x)break L;}", true),
    (b"break;", false),
    (b"continue;", false),
    (b"switch(x){case 0:continue;}", false),
    (b"L:{continue L;}", false),
    (b"L:{while(x)continue L;}", false),
    (b"L:if(x)while(y)continue L;", false),
    (b"L:switch(x){case 0:continue L;}", false),
    (b"while(x)break missing;", false),
    (b"while(x)continue missing;", false),
    (b"L:;break L;", false),
  ]
  for (bytes, valid) in cases {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_eq(result.has_errors(), !valid, msg="\{Repr(bytes)}")
    if !valid {
      assert_true(
        result
        .diagnostics()
        .any(diagnostic => diagnostic.code == InvalidJumpTarget),
      )
    }
    assert_false(
      result.diagnostics().any(diagnostic => diagnostic.code == InvalidAst),
    )
    result.tree.validate()
  }
}

///|
test "functions isolate outer loops switches and labels then restore the caller" {
  let cases : Array[(Bytes, Bool)] = [
    (b"L:while(x){function f(){break L;}break L;}", false),
    (b"while(x){function f(){continue;}break;}", false),
    (b"switch(x){case 0:function f(){break;}break;}", false),
    (b"L:{function f(){L:{break L;}}break L;}", true),
    (b"while(x){function f(){while(y)break;return x;}continue;}", true),
    (b"L:while(x){function f(){M:for(;;)continue M;}continue L;}", true),
  ]
  for (bytes, valid) in cases {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_eq(result.has_errors(), !valid, msg="\{Repr(bytes)}")
    if !valid {
      assert_eq(result.diagnostics().length(), 1)
      assert_eq(result.diagnostics()[0].code, InvalidJumpTarget)
    }
    result.tree.validate()
  }
}

///|
test "break continue and return respect all line terminator spellings and comment flags" {
  for
    newline in [
      "\n", "\r", "\r\n", "\u{2028}", "\u{2029}", "/*\n*/", "//line\n",
    ] {
    for word in ["break", "continue"] {
      let result = @parser.parse(
        input(@utf8.encode("while(x){\{word}\{newline}L;}")),
        lang=JavaScript,
      )
      assert_false(result.has_errors())
      let tree = result.tree
      guard tree.data(tree.child_at(tree.root(), 0)) is WhileStatement(_, body) else {
        fail("expected while")
      }
      assert_eq(tree.child_count(body), 2)
      assert_true(
        tree.data(tree.child_at(body, 0))
        is (BreakStatement(None) | ContinueStatement(None)),
      )
      tree.validate()
    }
    let result = @parser.parse(
      input(@utf8.encode("function f(){return\{newline}x;}")),
      lang=JavaScript,
    )
    assert_false(result.has_errors())
    guard result.tree.data(result.tree.child_at(result.tree.root(), 0))
      is FunctionDeclaration(_, _, _, _, body) else {
      fail("expected function")
    }
    assert_eq(result.tree.child_count(body), 2)
    assert_eq(
      result.tree.data(result.tree.child_at(body, 0)),
      ReturnStatement(None),
    )
    result.tree.validate()
  }
}

///|
test "throw forbids newline while preserving the following statement and clause owners" {
  for
    newline in [
      "\n", "\r", "\r\n", "\u{2028}", "\u{2029}", "/*\n*/", "//line\n",
    ] {
    let result = @parser.parse(
      input(@utf8.encode("throw\{newline}x;")),
      lang=JavaScript,
    )
    assert_eq(result.diagnostics().length(), 1)
    assert_eq(result.diagnostics()[0].code, LineTerminatorAfterThrow)
    assert_eq(result.tree.child_count(result.tree.root()), 2)
    guard result.tree.data(result.tree.child_at(result.tree.root(), 0))
      is ThrowStatement(argument) else {
      fail("expected throw")
    }
    assert_eq(result.tree.kind(argument), ErrorNode)
    result.tree.validate()
  }
  for bytes in [b"throw;", b"switch(x){case 0:throw case 1:break;}"] {
    let result = @parser.parse(input(bytes), lang=JavaScript)
    assert_true(
      result
      .diagnostics()
      .any(diagnostic => diagnostic.code == ExpectedExpression),
    )
    assert_false(
      result.diagnostics().any(diagnostic => diagnostic.code == InvalidAst),
    )
    result.tree.validate()
  }
}
