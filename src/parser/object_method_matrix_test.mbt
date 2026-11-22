///|
test "object methods accessors super and computed grammar survive every goal and retention mode" {
  let valid : Array[Bytes] = [
    b"({m(){}});", b"({m(a=1,{x},...[r]){return [a,x,r];}});", b"({get x(){return this.x;},set x(v){this.x=v;}});",
    b"({set x(v=1){this.x=v;},set y({x}){this.y=x;},set z([x]=[1]){this.z=x;}});",
    b"({async m(a){return await a;}});", b"({*m(a){yield;yield a;yield* values;}});",
    b"({async *m(a){yield await a;yield* values;}});", b"({async(){},get(){},set(){}});",
    b"({async get(){},async set(){},*get(){},*set(){},async *get(){},async *set(){}});",
    b"({async async(){},*async(){},get async(){},set async(v){}});", b"({get\nx(){},set/* line\n*/x(v){}});",
    b"({async/* same */m(){return await 1;}});", b"({async/* same */*m(){yield await 1;}});",
    b"({*/* line\n*/m(){yield 1;}});", b"({[key](){},get [key](){},set [key](v){}});",
    b"({async [key](){},*[key](){},async *[key](){}});", b"({'a'(){},1(){},1n(){},get 'b'(){},set 2(v){}});",
    b"({if(){},super(){},await(){},yield(){},null(){}});", b"({m(){return super.x;}});",
    b"({m(){return super[key];}});", b"({m(){return super.m(1,...rest);}});", b"({m(){return super[key](1);}});",
    b"({m(){return super.m?.(1);}});", b"({m(){return super.x?.y;}});", b"({m(){return super[key]?.();}});",
    b"({m(){super.x=1;super.x++;--super[key];delete super.x;}});", b"({m(){return new super.Factory();}});",
    b"({m(){return new super[key]();}});", b"({m(){return super.m`tag`;}});", b"({m(a=super.x){return a;}});",
    b"({m({[super.x]:a}=super.x){return a;}});", b"({m(){return ()=>super.x;}});",
    b"({m(){return async()=>await super.x;}});", b"({m(a=()=>super.x){return a;}});",
    b"({get x(){return super.x;},set x(v){super.x=v;}});", b"({async m(){return await super.m();}});",
    b"({*m(){yield super.x;yield* super.values;}});", b"({async *m(){yield await super.next();}});",
    b"({m(){return { [super.x](){return super.y;} };}});", b"({m(){function f(){return new.target;}return ()=>super.x;}});",
    b"({m(a=new.target){return ()=>new.target;}});", b"({m(a=1){('use strict');return a;}});",
    b"({m(eval,arguments){return arguments;}});", b"({m(\\u0061,b){return b;}});",
    b"({async \\u006d(){return await 1;},get \\u0078(){}});", b"({\\u0061sync(){},g\\u0065t(){},s\\u0065t(){}});",
    b"({__proto__(){},get __proto__(){},set __proto__(v){},__proto__:null});", b"({[(a,b)](){return 1;},[(a,b)]:2});",
    b"({[x in y](){return x;}});", b"async function f(){return {[await x](){return super.x;}};}",
    b"function* f(){return {[yield x](){return super.x;}};}", b"({m(){async(a={m(){return super.x;}});return super.x;}});",
    b"const f=(a={m(){return super.x;},async m(){return await super.x;}})=>a;", b"async function f(){const g=(a={m(){return super.x;}})=>a;return await g;}",
    b"({m(a=async function*(){yield await 1;}){return a;}});", b"({m(){return {x:function(){return this;},y:()=>super.x};}});",
    b"({m(){return super[super.x];}});",
  ]
  let invalid : Array[Bytes] = [
    b"({get x(a){}});", b"({get x(...a){}});", b"({set x(){}});", b"({set x(a,b){}});",
    b"({set x(...a){}});", b"({set x(...a,b){}});", b"({set x(...a=1){}});", b"({m(a,a){}});",
    b"({get x(a,a){}});", b"({m(a,\\u0061){}});", b"({m([a],{a}){}});", b"({m(a=1){'use strict';}});",
    b"({set x({a}){'use strict';}});", b"({m(eval){'use strict';}});", b"({async\nm(){}});",
    b"({async/* line\n*/m(){}});", b"({async\r\n*m(){}});", b"({async\xe2\x80\xa8m(){}});",
    b"({\\u0061sync m(){}});", b"({g\\u0065t x(){}});", b"({s\\u0065t x(v){}});",
    b"({async m:1});", b"({*m:1});", b"({get x:1});", b"({set x:1});", b"({get *x(){}});",
    b"({async get x(){}});", b"({async #x(){}});", b"({#x(){}});", b"({m(a=){}});",
    b"({m(...a,){}});", b"({m(...a=1){}});", b"({m()});", b"({[a,b](){}});", b"({[a,b]:1});",
    b"({get [a,b](){}});", b"({m(){super;}});", b"({m(){(super).x;}});", b"({m(){super?.x;}});",
    b"({m(){super?.();}});", b"({m(){super.#x;}});", b"({m(){super();}});", b"({m(){return ()=>super();}});",
    b"({m(a=super()){}});", b"({m(){new super();}});", b"({m(){new super;}});", b"({m(){new super.x?.();}});",
    b"super.x;", b"super[key];", b"super();", b"const f=()=>super.x;", b"function f(){return super.x;}",
    b"({m(){function f(){return super.x;}return super.x;}});", b"({m(){return function(){return ()=>super.x;};}});",
    b"({m(a=function(){return super.x;}){}});", b"({[super.x](){return super.x;}});",
    b"({m(a=super.x){}});super.x;", b"({async m(a=await x){}});", b"({*m(a=yield x){}});",
    b"({async *m({[await x]:a}){}});", b"({async *m([a=yield x]){}});", b"({async m(await){}});",
    b"({*m(yield){}});", b"({async m(){yield 1;}});", b"({*m(){await 1;}});", b"const {m(){}}=x;",
    b"({get x(){}}=source);", b"({set x(v){}}=source);", b"({async m(){}})=>0;",
    b"async function f(){const g=(a={[await x](){}})=>a;}",
  ]
  let mut checks = 0
  for source_type in [@parser.SourceType::Script, Module, CommonJs] {
    for bytes in valid {
      // eval/arguments parameters use object methods' sloppy mode only.
      if source_type == Module &&
        bytes == b"({m(eval,arguments){return arguments;}});" {
        continue
      }
      let result = @parser.parse(input(bytes), lang=JavaScript, source_type~)
      assert_false(
        result.has_errors(),
        msg="valid \{Repr(bytes)} \{Repr(source_type)} \{Repr(result.diagnostics())}",
      )
      checks += verify_expression_modes(bytes, source_type~)
    }
    for bytes in invalid {
      let result = @parser.parse(input(bytes), lang=JavaScript, source_type~)
      assert_true(
        result.has_errors(),
        msg="invalid \{Repr(bytes)} \{Repr(source_type)}",
      )
      checks += verify_expression_modes(bytes, source_type~)
    }
  }
  assert_eq(checks, (valid.length() + invalid.length()) * 24 - 8)
  println(
    "object-method-matrix valid=\{valid.length()} invalid=\{invalid.length()} policies=\{checks}",
  )
}

///|
test "method keys parameters and bodies retain caller and own suspension permissions" {
  let forms = [
    ("m", "return super.x;"),
    ("async m", "return await super.x;"),
    ("*m", "yield super.x;"),
    ("async *m", "yield await super.x;"),
  ]
  let inner = [
    "function(x=new.target){return x;}", "async function(x=new.target){return await x;}",
    "function*(x=new.target){yield x;}", "async function*(x=new.target){yield await x;}",
    "()=>super.x", "async()=>await super.x",
  ]
  let mut checks = 0
  for (name, body) in forms {
    for function in inner {
      let bytes = @utf8.encode(
        "({\{name}(a=\{function}){const b=(x={m(){return super.x;}})=>x;\{body}}});",
      )
      for source_type in [@parser.SourceType::Script, Module, CommonJs] {
        let result = @parser.parse(input(bytes), lang=JavaScript, source_type~)
        assert_false(
          result.has_errors(),
          msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
        )
        checks += verify_expression_modes(bytes, source_type~)
      }
    }
  }
  assert_eq(checks, 576)
}

///|
test "object methods inherit strict goals without acquiring automatic strictness" {
  let sources : Array[Bytes] = [
    b"({m(eval,arguments){return arguments;}});", b"({set x(eval){}});", b"({m(yield){return yield;}});",
    b"({m(await){return await;}});", b"({m(implements){return implements;}});", b"({get x(){with(o){}}});",
    b"({m(){if(x)function f(){}}});", b"({async m(yield){return await yield;}});",
  ]
  let mut checks = 0
  for bytes in sources {
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      let result = @parser.parse(input(bytes), lang=JavaScript, source_type~)
      assert_eq(
        result.has_errors(),
        source_type == Module,
        msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
      )
      checks += verify_expression_modes(bytes, source_type~)
    }
  }
  assert_eq(checks, 192)
}
