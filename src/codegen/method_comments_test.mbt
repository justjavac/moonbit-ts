///|
test "method prefix comments preserve async grammar and complete semantic fixed points" {
  let inputs : Array[Bytes] = [
    b"class/*\n*/C{/*\n*/static/*\n*/async m/*\n*/(x/*\n*/=/*\n*/1){return(/*\n*/) => super.value;}}",
    b"class C{static/*\r\n*/async *m(x){yield await x;}async/*same*/[/*\n*/key](x){return await x;}}",
    b"class C{static//prefix\nasync #m(){return await value;}#x;get/*\n*/#y(){return 1;}set/*\n*/#y(v){}}",
    b"class C{static/*\n*/get [key](){return 1;}static/*\n*/set [key](v){}*/*\n*/m(){yield 1;}}",
    b"({/*\n*/async m/*\n*/(x/*\n*/=1){return await x;}});", b"({/*\n*/async *m(){yield await value;},get/*\n*/[key](){return 1;},set/*\n*/[key](v){}});",
    b"class C{async/*same*/[/*\n*/(a,b)/*\n*/](x){return await x;}static/*\n*/#x=1;}",
    b"class C{static/*\n*/async '\xe7\xa7\x81'(){return await value;}static/*\n*/async 1(){return await value;}}",
  ]
  let mut checks = 0
  for bytes in inputs {
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      for preserve_parens in [false, true] {
        for tokens in [false, true] {
          let parsed = @parser.parse(
            source(bytes),
            lang=JavaScript,
            source_type~,
            preserve_parens~,
            tokens~,
          )
          assert_false(
            parsed.has_errors(),
            msg="input=\{Repr(bytes)} \{Repr(parsed.diagnostics())}",
          )
          for compact in [false, true] {
            let printed = @codegen.print(
              parsed.tree,
              comments=parsed.comments(),
              compact~,
            )
            let again = @parser.parse(
              parsed.source().revise(printed).unwrap(),
              lang=JavaScript,
              source_type~,
              preserve_parens~,
              tokens~,
            )
            assert_false(
              again.has_errors(),
              msg="input=\{Repr(bytes)} output=\{Repr(printed)} \{Repr(again.diagnostics())}",
            )
            @exprcheck.verify_round_trip(parsed, again)
            assert_eq(
              @codegen.print(again.tree, comments=again.comments(), compact~),
              printed,
            )
            checks += 1
          }
        }
      }
    }
  }
  assert_eq(checks, 192)
  println(
    "method-prefix-comment-regression sources=8 semantic-fixed-points=\{checks}",
  )
}
