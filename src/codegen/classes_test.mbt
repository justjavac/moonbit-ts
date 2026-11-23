///|
test "class output restores statement and heritage grouping and preserves complete typed semantics" {
  let sources : Array[Bytes] = [
    b"class C{}", b"class C{;;}", b"class C extends (a+b){}", b"class C extends (a?b:c){}",
    b"class C extends (a,b){}", b"class C extends (a=b){}", b"class C extends (a in b){}",
    b"class C extends (a=>a){}", b"class C extends async function(){}{}", b"class C extends new Base{}",
    b"class C extends new Base(){}", b"class C extends A?.B{}", b"class C extends class D{}{}",
    b"const C=class{};", b"const C=class Named extends B{};", b"(class{});", b"(class{}).name;",
    b"(class{})(value);", b"(class{}`tag`);", b"const x=new (class{})();", b"const x=()=>class{};",
    b"const x=()=>class Named{};", b"const x=[class{},class extends B{}];", b"function f(a=class extends new.target{}){return class{};}",
    b"async function f(){return class extends (await Base){};}", b"function* f(){return class extends (yield Base){};}",
    b"const o={m(){return class extends super.Base{};}};", b"/*before*/class /*name*/C /*base*/extends /*expr*/B /*open*/{ /*inside*/; }//after\n",
  ]
  let mut round_trips = 0
  for bytes in sources {
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      for preserve_parens in [false, true] {
        let parsed = @parser.parse(
          source(bytes),
          lang=JavaScript,
          source_type~,
          preserve_parens~,
        )
        assert_false(
          parsed.has_errors(),
          msg="\{Repr(bytes)} \{Repr(parsed.diagnostics())}",
        )
        for compact in [false, true] {
          let output = @codegen.print(
            parsed.tree,
            comments=parsed.comments(),
            compact~,
          )
          let again = @parser.parse(
            parsed.source().revise(output).unwrap(),
            lang=JavaScript,
            source_type~,
            preserve_parens~,
          )
          assert_false(
            again.has_errors(),
            msg="\{Repr(bytes)} output=\{Repr(output)} \{Repr(again.diagnostics())}",
          )
          @exprcheck.verify_round_trip(parsed, again)
          assert_eq(
            @codegen.print(again.tree, comments=again.comments(), compact~),
            output,
          )
          round_trips += 1
        }
      }
    }
  }
  assert_eq(round_trips, sources.length() * 3 * 2 * 2)
  println(
    "class-header-printer sources=\{sources.length()} semantic-round-trips=\{round_trips}",
  )
}

///|
test "class printer rejects diagnosed nonempty members and anonymous declaration fragments" {
  let result = @parser.parse(
    source(b"class C{static{arguments;}}"),
    lang=JavaScript,
  )
  assert_true(result.has_errors())
  try @codegen.print(result.tree) catch {
    @ast.AstError::InvalidPayload => ()
    error => fail("unexpected printer error \{Repr(error)}")
  } noraise {
    _ => fail("unsupported member printed as successful empty class")
  }
  let input = source(b"class{}")
  let span : @source.Span = { start: 0, end: input.length(), }
  let builder = @ast.Builder(input)
  let body = builder.class_body(builder.list([]), span)
  let declared = builder.class_declaration(None, None, body, span)
  let tree = builder.finish(builder.program(builder.list([declared]), span))
  tree.validate()
  try @codegen.print(tree) catch {
    @ast.AstError::InvalidPayload => ()
    error => fail("unexpected fragment printer error \{Repr(error)}")
  } noraise {
    _ => fail("ordinary anonymous declaration printed without an export owner")
  }
}

///|
test "class heritage printer groups update expressions independently of precedence" {
  for bytes in [b"class C extends (++value){}", b"class C extends (value++){}"] {
    let parsed = @parser.parse(
      source(bytes),
      lang=JavaScript,
      preserve_parens=false,
    )
    assert_false(parsed.has_errors())
    let output = @codegen.print(parsed.tree, compact=true)
    assert_eq(output, bytes)
    let again = @parser.parse(
      source(output),
      lang=JavaScript,
      preserve_parens=false,
    )
    @exprcheck.verify_round_trip(parsed, again)
  }
}
