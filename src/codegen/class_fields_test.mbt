///|
test "field printer preserves static private computed values precedence and comment semantics" {
  let sources : Array[Bytes] = [
    b"class C{x;static #x=1;[key]=value;}", b"class C{static;static=1;static static;}",
    b"class C{async;get;set;accessor;static async;}", b"class C{static\nx;async\ny;}",
    b"class C{x\ny\nz=1}", b"class C{x=a\n(b);y=a\n[b];z=a\n+ b;w=a\n`tag`;}", b"class C{x=a++\ny=1;}",
    b"class C{'x'=1;1=2;1n=3;}", b"class C{st\\u0061tic=1;#\\u79c1=ref;}", b"class C{[(a,b)]=(a,b);[(a=b)]=a?b:c;}",
    b"class C{[key in map]=value in table;}", b"class C{['constructor']=1;static ['prototype']=2;}",
    b"class C{x=new.target;y=()=>new.target;z=super.value;w=()=>super.value;}", b"class C{x=function(){return arguments;};y={m(){return arguments;}};}",
    b"class C{x=()=>({value});y=()=>class{value=1;};static z=class{#inner=1;};}",
    b"const x=new(class{field=1;})();const y=(class{field=1;}).name;", b"class C{x=`a${{y:1}.y}b`;static y=/a/u;}",
    b"async function f(){return class{[await key]=1;x=async()=>await value;};}",
    b"function* f(){return class{[yield key]=1;x=function*(){yield value;};};}",
    b"const o={m(){return class{[super.key]=()=>super.value;};}};", b"/*lead*/class C{/*body*/static/*static*/#x/*key*/=/*value*/1/*end*/;/*next*/[/*open*/key/*close*/]/*equals*/=/*init*/value;/*last*/}//tail\n",
    b"class C{x=//initializer\nvalue;[key//computed\n]=value;static//modifier\n#x;//field\ny;}",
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
          @exprcheck.verify_round_trip(parsed, again) catch {
            error =>
              fail(
                "field source=\{Repr(bytes)} parens=\{preserve_parens} compact=\{compact} output=\{Repr(output)}: \{Repr(error)}",
              )
          }
          assert_eq(
            @codegen.print(again.tree, comments=again.comments(), compact~),
            output,
          )
          round_trips += 1
        }
      }
    }
  }
  assert_eq(round_trips, sources.length() * 12)
  println(
    "class-field-printer sources=\{sources.length()} semantic-round-trips=\{round_trips}",
  )
}

///|
test "field printer inserts explicit semicolons and refuses malformed fields and output budgets" {
  let parsed = @parser.parse(
    source(b"class C{x\ny=1\nstatic #z}"),
    lang=JavaScript,
  )
  assert_false(parsed.has_errors())
  assert_eq(
    @codegen.print(parsed.tree, compact=true),
    b"class C{x;y=1;static #z;}",
  )
  assert_eq(
    @codegen.print(parsed.tree),
    b"class C {\n  x;\n  y = 1;\n  static #z;\n}\n",
  )
  for
    bytes in [
      b"class C{x=;}", b"class C{constructor;}", b"class C{x=arguments;}", b"class C{x,y;}",
    ] {
    let bad = @parser.parse(source(bytes), lang=JavaScript)
    assert_true(bad.has_errors())
    try @codegen.print(bad.tree) catch {
      @ast.AstError::InvalidPayload => ()
      error => fail("unexpected diagnosed field print error \{Repr(error)}")
    } noraise {
      _ => fail("diagnosed field printed as valid")
    }
  }
  for (max_output, max_depth) in [(8, 512), (1024, 1)] {
    try @codegen.print(parsed.tree, max_output~, max_depth~) catch {
      @ast.AstError::CapacityLimit => ()
      error => fail("unexpected field print budget error \{Repr(error)}")
    } noraise {
      _ => fail("field print budget not enforced")
    }
  }
}
