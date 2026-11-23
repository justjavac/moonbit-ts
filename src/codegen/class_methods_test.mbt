///|
test "class method printer preserves all member function metadata raw keys and lexical super in round trips" {
  let sources : Array[Bytes] = [
    b"class C{m(){return 1;}}", b"class C{constructor(x){this.x=x;}m(a=1,...rest){return [a,rest];}}",
    b"class C extends Base{constructor(x=super.value){super(x);}m(){return super.value;}}",
    b"class C extends Base{constructor(){(()=>super())();}m(){return ()=>super.value;}}",
    b"class C extends Base{constructor(x=(()=>super())()){super();}}", b"class C{static m(){return super.value;}static constructor(){return new.target;}}",
    b"class C{static async constructor(){await value;}static *constructor(){yield value;}}",
    b"class C{get x(){return this.x;}set x(v){this.x=v;}}", b"class C{static get x(){return 1;}static set x({v}=obj){this.x=v;}}",
    b"class C{async m(a=1){return await a;}}", b"class C{*m(a){yield a;yield* values;}}",
    b"class C{async *m(){yield await value;for await(const x of values){yield x;}}}",
    b"class C{#m(){return 1;}static #n(){return 2;}get #x(){return 1;}set #x(v){}}",
    b"class C{[key](x){return x;}static [name](){return super.value;}}", b"class C{[(left,right)](x){return x;}async ['constructor'](){await value;}}",
    b"class C{'m'(){return 1;}1(){return 2;}1n(){return 3;}}", b"class C{'constructor'(){return;}['constructor'](){return 1;}}",
    b"class C{c\\u006fnstructor(){return;}m\\u0065thod(){return new.target;}}", b"class C{static(){return 1;}async(){return 2;}get(){return 3;}set(){return 4;}}",
    b"class C{async\nx(){}get\ny(){}set\nz(v){}static\nw(){}}", b"class C{st\\u0061tic\nx(){}g\\u0065t\ny(){}s\\u0065t\nz=1;}",
    b"async function f(){class C{[await key](){return 1;}async m(){return await value;}}}",
    b"function* f(){class C{[yield key](){return 1;}*m(){yield value;}}}", b"class C{m(x=new.target){return ()=>new.target;}n(x=super.value){return arguments;}}",
    b"class C{m(){return function(){return arguments;};}n(){return {m(){return super.value;}};}}",
    b"const C=class extends Base{constructor(...args){super(...args);}get value(){return super.value;}};",
    b"class C{x=1;m(){return this.x;}static y=2;static n(){return this.y;}#z=3;#p(){return this.#z;}}",
    b"for(let C=class{[key in map](){return value in table;}};;){break;}", b"class C{m(a={x:1}){return `${{v:1}.v}`;}static n(){if(x)/}/.test(x);}}",
    b"/*lead*/class C{/*m*/async/*a*/[/*k*/key/*e*/]/*p*/(x/*q*/=1/*r*/){/*b*/return/*v*/ x;/*c*/}/*t*/static/*s*/#n(){/*in*/return 1;}/*last*/}//tail\n",
    b"class C{async//field\nm(){}get//getter\nx(){return 1;}static//static\n#n(){return 2;}}",
    b"class C{m(){return class{constructor(){}n(){return super.value;}};}x=class{m(){return arguments;}};}",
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
                "method source=\{Repr(bytes)} parens=\{preserve_parens} compact=\{compact} output=\{Repr(output)}: \{Repr(error)}",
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
  assert_eq(round_trips, 384)
  println("class-method-printer sources=32 semantic-round-trips=384")
}

///|
test "method printer emits compact canonical syntax and refuses diagnosed trees and output budgets" {
  let bytes = b"class C extends B{constructor(x){super(x);}static async *[key](x){yield await x;}get value(){return super.value;}set value(v){this.x=v;}}"
  let parsed = @parser.parse(source(bytes), lang=JavaScript)
  assert_false(parsed.has_errors())
  assert_eq(@codegen.print(parsed.tree, compact=true), bytes)
  for
    invalid in [
      b"class C{async constructor(){}}", b"class C{constructor(){}constructor(){}}",
      b"class C{get x(v){}}", b"class C{set x(...v){}}", b"class C{m(){super();}}",
      b"class C{static prototype(){}}", b"class C{#constructor(){}}", b"class C{m(a=1){'use strict';}}",
    ] {
    let bad = @parser.parse(source(invalid), lang=JavaScript)
    assert_true(bad.has_errors())
    try @codegen.print(bad.tree) catch {
      @ast.AstError::InvalidPayload => ()
      error => fail("unexpected diagnosed method print error \{Repr(error)}")
    } noraise {
      _ => fail("diagnosed method printed as valid")
    }
  }
  for (max_output, max_depth) in [(8, 512), (4096, 1)] {
    try @codegen.print(parsed.tree, max_output~, max_depth~) catch {
      @ast.AstError::CapacityLimit => ()
      error => fail("unexpected method print budget error \{Repr(error)}")
    } noraise {
      _ => fail("method print budget did not stop")
    }
  }
}

///|
test "method printer checks malformed accessor function parameters in structurally valid AST fragments" {
  let input = source(b"x")
  let span : @source.Span = { start: 0, end: 1, }
  for
    (kind, count, rest) in [
      (@ast.MethodKind::Get, 1, false),
      (Set, 0, false),
      (Set, 1, true),
    ] {
    let builder = @ast.Builder(input)
    let key = builder.identifier(span, role=Name)
    let parameter = builder.identifier(span, role=Binding)
    let argument = if rest {
      builder.rest_element(parameter, span)
    } else {
      parameter
    }
    let parameters = builder.list(if count == 0 { [] } else { [argument] })
    let block = builder.block(builder.list([]), span)
    let function = builder.function_expression(None, parameters, block, span)
    let item = builder.method_definition(key, function, span, kind~)
    let body = builder.class_body(builder.list([item]), span)
    let declared = builder.class_declaration(Some(key), None, body, span)
    let tree = builder.finish(builder.program(builder.list([declared]), span))
    tree.validate()
    try @codegen.print(tree) catch {
      @ast.AstError::InvalidPayload => ()
      error => fail("unexpected malformed accessor print error \{Repr(error)}")
    } noraise {
      _ => fail("malformed accessor printed")
    }
  }
}
