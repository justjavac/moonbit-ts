///|
test "static printer preserves direct body scopes private pairs comments and complete semantic round trips" {
  let sources : Array[Bytes] = [
    b"class C{static{}}", b"class C{static{x();}static{y();}}", b"class C{x=1;static{this.x=2;}m(){return this.x;}static{this.y=3;}}",
    b"class C extends B{static{super.value;new.target;()=>super.value;()=>new.target;}}",
    b"class C{static{const f=()=>{return 1;};const g=async()=>await value;}}", b"class C{static{function f(){return arguments;}const g=function*(){yield value;};}}",
    b"class C{static{const o={m(){return arguments;},async n(){return await value;}};}}",
    b"class C{static{while(x){break;}outer:for(;;){continue outer;}}}", b"class C{static{switch(x){case 1:break;default:break;}}}",
    b"class C{static{try{throw x;}catch(e){this.e=e;}finally{cleanup();}}}", b"class C{static{class D{static{this.x=1;}m(){return arguments;}}}}",
    b"class C{static #x=1;static{this.#x=2;}static #m(){return this.#x;}}", b"class C{get #x(){return 1;}set #x(v){}static{}}",
    b"class C{static get #x(){return 1;}static set #x(v){}static{}}", b"class C{#x=class{#x=1;};static{const D=class{#x=2;};}}",
    b"class C{static{\"use strict\";\"ordinary\";this.x=1;}}", b"class C{static{this.await;({await:1});this.yield;({arguments:1});}}",
    b"async function f(){class C{static{this.x=1;}}return await value;}", b"function* f(){class C{static{this.x=1;}}yield value;}",
    b"function f(a=class{static{this.x=new.target;}}){return a;}", b"/*lead*/class C{/*prefix*/static/*open*/{/*body*/this.x=1;/*end*/}/*tail*/}//eof\n",
    b"class C{static//open\n{/*empty*/}static/*next*/{x();/*end*/}}", b"class C{static{if(x)/}/.test(x);const pattern=/[}]/;const q=`${{x:1}.x}`;}}",
    b"class C{#x;get #y(){return this.#x;}set #\\u0079(v){this.#x=v;}static{const D=class{#x;};}}",
  ]
  let mut checks = 0
  for bytes in sources {
    for source_type in [@parser.SourceType::Module, Script, CommonJs] {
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
        parsed.tree.validate()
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
                "static source=\{Repr(bytes)} output=\{Repr(output)}: \{Repr(error)}",
              )
          }
          assert_eq(
            @codegen.print(again.tree, comments=again.comments(), compact~),
            output,
          )
          checks += 1
        }
      }
    }
  }
  println(
    "class-static-printer sources=\{sources.length()} semantic-round-trips=\{checks}",
  )
}

///|
test "static printer refuses recovered bodies private conflicts and output limits" {
  for
    bytes in [
      b"class C{static{return;}}", b"class C{static{await value;}}", b"class C{static{arguments;}}",
      b"class C{#x;#x;}",
    ] {
    let parsed = @parser.parse(source(bytes), lang=JavaScript)
    assert_true(parsed.has_errors())
    try @codegen.print(parsed.tree) catch {
      @ast.AstError::InvalidPayload => ()
      error => fail("unexpected invalid static printer error \{Repr(error)}")
    } noraise {
      _ => fail("diagnosed static printed as successful")
    }
  }
  let parsed = @parser.parse(
    source(b"class C{static{while(x){break;}}}"),
    lang=JavaScript,
  )
  assert_false(parsed.has_errors())
  for (max_output, max_depth) in [(8, 512), (4096, 1)] {
    try @codegen.print(parsed.tree, max_output~, max_depth~) catch {
      @ast.AstError::CapacityLimit => ()
      error => fail("unexpected static printer budget error \{Repr(error)}")
    } noraise {
      _ => fail("static printer did not exhaust limit")
    }
  }
}
