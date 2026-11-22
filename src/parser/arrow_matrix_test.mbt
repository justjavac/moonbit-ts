///|
test "ordinary and async arrow cover matrix preserves grammar and every retention policy" {
  let valid : Array[Bytes] = [
    b"const f=x=>x;", b"const f=()=>0;", b"const f=()=>{};", b"const f=()=>({x:1});",
    b"const f=(a,b)=>a+b;", b"const f=(a,b,)=>a+b;", b"const f=(a=1,b=a+1)=>b;",
    b"const f=([a,,b=1],{x:y},...rest)=>{return y;};", b"const f=({a=1,[key]:value,...rest}={})=>a;",
    b"const f=(...[a=1,...tail])=>tail;", b"const f=(...{length})=>length;", b"const f=({})=>0;",
    b"const f=([])=>0;", b"const f=a=>b=>a+b;", b"const f=(a=(()=>1)())=>a;", b"const f=(a=function(b=1){return b;})=>a;",
    b"const f=(a=b in c)=>a;", b"const f=(a=(b,c))=>a;", b"const f=(a='x',b=`x${a}`)=>b;",
    b"const f=async x=>x;", b"const f=async (a,b=1)=>a+b;", b"const f=async ()=>{};",
    b"const f=async (...rest)=>rest;", b"const f=async ({a},[b=1])=>a+b;", b"const f=async=>async;",
    b"const f=\\u0061sync=>0;", b"async\nx=>x;", b"const f=(a)=>{'use strict';return a;};",
    b"const f=(a=1)=>{('use strict');return a;};", b"function f(){return (a=new.target)=>()=>new.target;}",
    b"function f(){return async (a=new.target)=>{return new.target;};}", b"for(let f=(a=1 in {})=>a;;)break;",
    b"for(let f=a=>(a in {});;)break;", b"const f=()=>({x:1})+value;", b"const f=()=>({x:1}).x;",
    b"(x=>x)(1);", b"(x=>x).name;", b"(x=>x)`text`;", b"new(x=>x)();", b"async({x:1},...values);",
    b"({x:y=1}=value);", b"({__proto__:a,__proto__:b})=>a+b;", b"/* lead */async /* a */(/* b */x,/* c */y)/* d */=>/* body */{return x;}// end\n",
    b"const f=(/* newline\n*/a) /* same */=>a;", b"const f=()=>// body\nx;",
  ]
  let invalid : Array[Bytes] = [
    b"(a,a)=>a;", b"(a,\\u0061)=>0;", b"([a,a])=>0;", b"({a,b:a})=>0;", b"(a,...a)=>0;",
    b"async (a,a)=>0;", b"(a=1,a)=>0;", b"(...rest,)=>0;", b"(...rest,a)=>0;", b"(...rest=1)=>0;",
    b"(...[a]=[])=>0;", b"([a.x])=>0;", b"({x:a.b})=>0;", b"([a+=1])=>0;", b"((a))=>0;",
    b"(a+b)=>0;", b"(1)=>0;", b"(,a)=>0;", b"(a,,b)=>0;", b"(a=1)=>{'use strict';};",
    b"({})=>{'use strict';};", b"(...a)=>{'use strict';};", b"eval=>{'use strict';};",
    b"arguments=>{'use strict';};", b"yield=>{'use strict';};", b"async await=>0;",
    b"async (await)=>0;", b"async ({await})=>0;", b"async (a=await)=>0;", b"async\n(x)=>x;",
    b"a\n=>a;", b"(a)\n=>a;", b"(a)/* newline\n*/=>a;", b"async(a)/* newline\n*/=>a;",
    b"a\xe2\x80\xa8=>a;", b"a+x=>x;", b"!x=>x;", b"new x=>x;", b"x=>{}+y;", b"a=x=>{}+y;",
    b"a?b:x=>{}+y;", b"outer:while(x){const f=()=>{continue outer;};break outer;}",
    b"while(x){const f=()=>{break;};break;}", b"switch(x){case 0:const f=()=>{break;};break;}",
    b"const f=(a={x=1})=>a;", b"\\u0061sync x=>x;",
  ]
  let mut checks = 0
  assert_eq(valid.length(), 45)
  assert_eq(invalid.length(), 46)
  for source_type in [@parser.SourceType::Script, Module, CommonJs] {
    for bytes in valid {
      let result = @parser.parse(input(bytes), lang=JavaScript, source_type~)
      assert_false(
        result.has_errors(),
        msg="valid \{Repr(bytes)} \{Repr(result.diagnostics())}",
      )
      checks += verify_expression_modes(bytes, source_type~)
    }
    for bytes in invalid {
      let result = @parser.parse(input(bytes), lang=JavaScript, source_type~)
      assert_true(result.has_errors(), msg="invalid \{Repr(bytes)}")
      checks += verify_expression_modes(bytes, source_type~)
    }
  }
  assert_eq(checks, 2184)
}

///|
test "arrow duplicates strict obligations and newline diagnostics use canonical spans" {
  for
    (bytes, code, spelling) in [
      (b"(a,\\u0061)=>0;", @diagnostics.Code::DuplicateParameter, b"\\u0061"),
      (b"(a)/* \n */=>a;", LineTerminatorBeforeArrow, b"=>"),
      (b"(a=1)=>{'use strict';};", StrictNonSimpleParameters, b"'use strict'"),
      (b"eval=>{'use strict';};", InvalidBindingIdentifier, b"eval"),
    ] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Script,
    )
    let diagnostic = result.diagnostics().filter(d => d.code == code)[0]
    assert_eq(result.source().slice(diagnostic.span), Some(spelling[:]))
  }
}

///|
test "arrow lexical new target return and await identifier environments restore by goal" {
  let bytes = b"const a=()=>new.target;const b=(x=new.target)=>x;const c=()=>{return 1;};new.target;return 0;"
  for source_type in [@parser.SourceType::Script, Module, CommonJs] {
    let result = @parser.parse(input(bytes), lang=JavaScript, source_type~)
    assert_eq(result.has_errors(), source_type != CommonJs)
    if source_type != CommonJs {
      assert_eq(
        result.diagnostics().filter(d => d.code == InvalidMetaProperty).length(),
        3,
      )
      assert_eq(
        result.diagnostics().filter(d => d.code == UnsupportedSyntax).length(),
        1,
      )
    }
    result.tree.validate()
  }
  for
    (bytes, script_valid) in [
      (b"const f=(await)=>await;", true),
      (b"const f=(yield)=>yield;", true),
      (b"const f=async ()=>{const g=(await)=>0;};", false),
      (b"const f=async ()=>{const g=await=>0;};", false),
      (b"const f=async ()=>{const g=()=>await;};", true),
      (
        b"const f=async ()=>{const g=function await(await){return await;};};", true,
      ),
      (b"const f=async ()=>{function await(){};};", false),
    ] {
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      let result = @parser.parse(input(bytes), lang=JavaScript, source_type~)
      assert_eq(
        result.has_errors(),
        source_type == Module || !script_valid,
        msg="\{Repr(bytes)} \{Repr(source_type)} \{Repr(result.diagnostics())}",
      )
      result.tree.validate()
    }
  }
  let deferred = @parser.parse(
    input(b"const execute=(promise)=>{await promise;};"),
    lang=JavaScript,
  )
  assert_true(deferred.has_errors())
}
