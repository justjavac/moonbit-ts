///|
test "async generator await yield grammar survives all goals and retention modes" {
  let valid : Array[Bytes] = [
    b"async function f(a){return await a;}", b"const f=async function(a){return await a;};",
    b"function* f(a){yield a;return yield* values;}", b"const f=function* g(){yield;yield 1;};",
    b"async function* f(a){yield await a;yield* values;}", b"const f=async function*(){return await (yield 1);};",
    b"const f=async a=>await a;", b"const f=async ()=>{return await value;};", b"function* f(){yield\nx;yield* values;}",
    b"function* f(){yield/* newline\n*/x;yield*\nvalues;}", b"function* f(){yield\r\nx;yield\xe2\x80\xa8x;}",
    b"async/* same */function f(){return await/* line\n*/x;}", b"function/* line\n*/* f(){yield 1;}",
    b"async\nfunction f(){return 1;}", b"async/* line\n*/function f(){return 1;}",
    b"function* f(a=1,{x},...[r]){yield a;yield r;return x;}", b"async function f(a=1,{x},...[r]){return await x;}",
    b"async function* f(a=1,[b=2],{x},...r){yield await b;return await x;}", b"async function f(){function g(a=1){return a;}return await input;}",
    b"function* f(){const g=(a=function*(){yield 1;})=>a;yield g;}", b"function* f(a=new.target){const g=(x=new.target)=>new.target;yield g;}",
    b"async function f(){return await /r/.exec(input);}", b"function* f(){yield /r/;yield /r/g;yield /=/;}",
    b"function* f(){yield ({x}=value);yield [a,...b];yield {await:1,yield:2};}",
    b"function* f(){const g=async (x=(()=>0)())=>await x;yield g;}", b"const f=function*(){const a=yield 1?2:3;yield* (a,b);return (yield,1);};",
    b"function* f(){yield yield yield* values;}", b"async function* f(){yield await x;const z=await (yield 1);return yield* await source;}",
    b"async function f(){const a=(await v)**2;return 2**await v;}", b"function* f(){const a=(yield x)**2;return 2**(yield x);}",
    b"function* f(){(yield x).a;(yield x)(1);(yield x)?.a;(yield x)`t`;new (yield x)();}",
    b"async function f(){(await x).a;(await x)(1);(await x)?.a;(await x)`t`;new (await x)();}",
    b"function* f(){yield* x in y;for(yield (x in y);;){break;}}", b"function* f(){for(let a=(yield x in y);;){break;}}",
    b"async function f(){for(let a=await (x in y);;){break;}}", b"function* f(){async(a=(yield 1));}",
    b"async function f(){async(a=await x);}", b"const f=(x=async ()=>await value)=>x;",
    b"const f=(x=async function*(){yield await value;})=>x;", b"async function f(){const g=({[key]:x=async ()=>await value})=>x;return await g;}",
    b"function* f(){yield (a,b);yield a=b=>b;yield* x=>x;}", b"function* f(){yield+1;yield-1;yield!x;yield++x;yield typeof x;}",
    b"function* f(){yield;yield,1;(yield)?x:y;}", b"function* f(){yield [1];yield\n[2];yield {x:1};yield\n{x:1;}}",
    b"async function f(){return await await x;}", b"async function* f(){yield* await (yield value);}",
    b"const f=async(x=1)=>{('use strict');return await x;};",
  ]
  let invalid : Array[Bytes] = [
    b"async function f(a=await x){}", b"async function f([a=await x]){}", b"async function f({[await x]:a}){}",
    b"async function* f(a=await x){}", b"function* f(a=yield 1){}", b"function* f([a=yield 1]){}",
    b"function* f({[yield x]:a}){}", b"async function* f(a=yield 1){}", b"async function f(await){}",
    b"function* f(yield){}", b"const f=async function await(){};", b"const f=function* yield(){};",
    b"function* f([a],a){}", b"async function f(a=1){'use strict';}", b"function* f({a}){'use strict';}",
    b"async function* f(...a){'use strict';}", b"async function f(){const g=(a=await x)=>a;}",
    b"function* f(){const g=(a=yield 1)=>a;}", b"async function f(){const g=({[await x]:a})=>a;}",
    b"function* f(){const g=({[yield x]:a})=>a;}", b"async function f(){const g=([a=await x])=>a;}",
    b"function* f(){const g=([a=yield x])=>a;}", b"const f=async (a=await x)=>a;",
    b"function* f(){const g=async (a=yield x)=>a;}", b"async function f(){return await x**2;}",
    b"async function f(){await x=1;}", b"function* f(){(yield x)=1;}", b"function* f(){return 1+yield 2;}",
    b"function* f(){return !yield 2;}", b"async function f(){await;}", b"function* f(){yield*;}",
    b"function* f(){yield*\n;}", b"function* f(){yield\n*values;}", b"function* f(){yield/* newline\n*/*values;}",
    b"function* f(){yield**2;}", b"async function f(){\\u0061wait x;}", b"function* f(){\\u0079ield 1;}",
    b"\\u0061sync function f(){}", b"const f=async\nfunction(a){};", b"const f=async/* newline\n*/function(a){};",
    b"if(x)async function f(){}", b"if(x)function* f(){}", b"label:async function f(){}",
    b"label:function* f(){}", b"while(x)async function f(){}", b"function* f(){new yield 1;}",
    b"async function f(){new await x;}", b"function* f(){async function yield(){}}",
    b"async function f(){function await(){}}", b"function* f(){const g=yield=>0;}",
    b"async function f(){const g=await=>0;}", b"const f=()=>{await value;};", b"const f=async()=>{yield value;};",
  ]
  let mut checks = 0
  for source_type in [@parser.SourceType::Script, Module, CommonJs] {
    for bytes in valid {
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
  assert_eq(valid.length(), 47)
  assert_eq(invalid.length(), 53)
  assert_eq(checks, 2400)
}

///|
test "module top level await and sloppy await yield identifiers have separate contracts" {
  let cases : Array[(Bytes, Bool, Bool)] = [
    (b"const x=await input;", false, true),
    (b"const x=await;", true, false),
    (b"async function f(a,a){}", true, false),
    (b"function* f(a,a){}", true, false),
    (b"async function* f(a,a){}", true, false),
    (b"async function f(a,\\u0061){}", true, false),
    (b"function* yield(){yield 1;}", true, false),
    (b"async function await(){return await input;}", true, false),
    (b"const f=async function yield(){return await input;};", true, false),
    (b"const f=function* await(){yield 1;};", true, false),
    (b"function* f(){const a=()=>yield;yield a;}", true, false),
    (b"async function f(){const a=()=>await;return await a;}", true, false),
    (
      b"async function f(){const a=function await(await){return await;};return await a;}",
      true, false,
    ),
    (
      b"function* f(){const a=function yield(yield){return yield;};yield a;}", true,
      false,
    ),
    (b"const f=(x=yield)=>x;", true, false),
    (b"const f=(x=await)=>x;", true, false),
    (b"async function f(yield){return await yield;}", true, false),
    (b"function* f(await){yield await;}", true, false),
    (b"'use strict';function* yield(){yield 1;}", false, false),
    (b"'use strict';async function f(yield){}", false, false),
  ]
  let mut checks = 0
  for (bytes, script_valid, module_valid) in cases {
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      let result = @parser.parse(input(bytes), lang=JavaScript, source_type~)
      let expected = if source_type == Module {
        module_valid
      } else {
        script_valid
      }
      assert_eq(
        result.has_errors(),
        !expected,
        msg="\{Repr(bytes)} \{Repr(source_type)} \{Repr(result.diagnostics())}",
      )
      checks += verify_expression_modes(bytes, source_type~)
    }
  }
  assert_eq(checks, 480)
}

///|
test "cover parameter suspension checks skip nested function and arrow boundaries" {
  let forms = [
    ("", "", "return x;"),
    ("async ", "", "return await x;"),
    ("", "*", "yield x;return x;"),
    ("async ", "*", "yield await x;return await x;"),
  ]
  let inner_forms = [
    "function(x=new.target){return x;}", "async function(x=new.target){return await x;}",
    "function*(x=new.target){yield x;return x;}", "async function*(x=new.target){yield await x;return await x;}",
    "(x=new.target)=>x", "async(x=new.target)=>await x",
  ]
  let mut checks = 0
  for (prefix, star, body) in forms {
    for inner in inner_forms {
      let text = "\{prefix}function\{star} f(x=\{inner}){const a=(y=\{inner})=>y;\{body}}"
      let bytes = @utf8.encode(text)
      for source_type in [@parser.SourceType::Script, Module, CommonJs] {
        let result = @parser.parse(input(bytes), lang=JavaScript, source_type~)
        assert_false(
          result.has_errors(),
          msg="\{text} \{Repr(result.diagnostics())}",
        )
        checks += verify_expression_modes(bytes, source_type~)
      }
    }
  }
  assert_eq(checks, 576)
}
