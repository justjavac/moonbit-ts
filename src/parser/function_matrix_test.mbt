///|
fn verify_function_policies(
  bytes : Bytes,
  source_type~ : @parser.SourceType,
) -> Int32 raise {
  verify_expression_modes(bytes, source_type~) catch {
    error =>
      fail(
        "function policy failure: \{Repr(bytes)} \{Repr(source_type)} \{Repr(error)}",
      )
  }
}

///|
test "ordinary function matrix preserves grammar fields and diagnostics in all policies" {
  let valid : Array[Bytes] = [
    b"function f(){}", b"function f(a){}", b"function f(a,){}", b"function f(a,b,){}",
    b"function f(a=1,b=a+1){return b;}", b"function f([a,,b=seed],{x:c},...rest){return c;}",
    b"function f({}){}", b"function f([]){}", b"function f(...rest){return rest;}",
    b"function f(...[a=1,...tail]){return tail;}", b"function f(...{length}){return length;}",
    b"function f({a=1,[key]:value,...rest}={}){return a;}", b"function f(a=b in c){}",
    b"function f(a=(b,c)){}", b"function f(a=new.target){return a;}", b"function f([a=new.target]){}",
    b"const f=function(){};", b"const f=function named(a){return a;};", b"const f=function(){}();",
    b"const f=function(){}.x;", b"const f=function(){}[key];", b"const f=function(){}`x`;",
    b"const f=new function(a){return a;}(1);", b"const f=new function(){}.x(1);",
    b"const f=function(a=function(b=1){return b;}){return a();};", b"const f=function a(a=1){return a;};",
    b"function f({[a]:b},a){}", b"function f(a=b,b=1){}", b"function f({key:a=seed},seed=1){}",
    b"function f(a='value',b=`${a}`){return b;}", b"function f(a=function(){'use strict';return new.target;}){return a;}",
    b"/* lead */function f(/* param */a,{x}/* close */)/* body */{return x;}",
  ]
  let invalid : Array[(Bytes, @diagnostics.Code)] = [
    (b"function(){}", InvalidBindingIdentifier),
    (b"function f(...rest,){}", InvalidParameter),
    (b"function f(...rest,a){}", InvalidParameter),
    (b"function f(...rest=1){}", InvalidParameter),
    (b"function f(...[a]=[]){}", InvalidParameter),
    (b"function f((a)){}", InvalidBindingIdentifier),
    (b"function f(a.x){}", ExpectedToken),
    (b"function f([a.x]){}", InvalidBindingIdentifier),
    (b"function f({x:a.b}){}", InvalidBindingIdentifier),
    (b"function f([a+=1]){}", InvalidBindingIdentifier),
    (b"function f(1){}", InvalidBindingIdentifier),
    (b"function f(,a){}", InvalidBindingIdentifier),
    (b"function f(,,){}", InvalidBindingIdentifier),
    (b"function f(a,a=1){}", DuplicateParameter),
    (b"function f({a},a){}", DuplicateParameter),
    (b"function f([a,a]){}", DuplicateParameter),
    (b"function f({a,b:a}){}", DuplicateParameter),
    (b"function f(...[a,a]){}", DuplicateParameter),
    (b"const f=function(a=1,\\u0061){};", DuplicateParameter),
    (b"function f({}){'use strict';}", StrictNonSimpleParameters),
    (b"function f([a]){'use strict';}", StrictNonSimpleParameters),
    (b"function f(...a){'use strict';}", StrictNonSimpleParameters),
    (b"function f(a=1){'other';'use strict';}", StrictNonSimpleParameters),
    (b"const f=function eval(){'use strict';};", InvalidBindingIdentifier),
    (b"const f=function arguments(){'use strict';};", InvalidBindingIdentifier),
    (b"function f(eval){'use strict';}", InvalidBindingIdentifier),
    (b"function f(\\u0065val){'use strict';}", InvalidBindingIdentifier),
    (b"function f(yield){'use strict';}", InvalidBindingIdentifier),
    (b"function f(implements){'use strict';}", InvalidBindingIdentifier),
    (b"while(x){function f(){continue;}break;}", InvalidJumpTarget),
    (
      b"outer:while(x){function f(a=function(){break outer;}){}break outer;}",
      InvalidJumpTarget,
    ),
    (
      b"switch(x){case 0:function f(a=function(){break;}){}break;}",
      InvalidJumpTarget,
    ),
    (b"function f(a=function(x,x){'use strict';}){}", DuplicateParameter),
    (b"function f(a={x=1}){}", InvalidObjectProperty),
  ]
  assert_eq(valid.length(), 32)
  assert_eq(invalid.length(), 34)
  let goals : Array[@parser.SourceType] = [Script, Module, CommonJs]
  let mut checks = 0
  for source_type in goals {
    for bytes in valid {
      let result = @parser.parse(input(bytes), lang=JavaScript, source_type~)
      assert_false(
        result.has_errors(),
        msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
      )
      checks += verify_function_policies(bytes, source_type~)
    }
    for (bytes, code) in invalid {
      let result = @parser.parse(input(bytes), lang=JavaScript, source_type~)
      assert_true(result.has_errors(), msg="\{Repr(bytes)}")
      assert_true(
        result.diagnostics().any(d => d.code == code),
        msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
      )
      checks += verify_function_policies(bytes, source_type~)
    }
  }
  assert_eq(checks, 1584)
}

///|
test "function exits restore new target and return permissions by source goal" {
  let bytes = b"function f(a=new.target){return a;}new.target;return 0;"
  let mut checks = 0
  for source_type in [@parser.SourceType::Script, Module, CommonJs] {
    let result = @parser.parse(input(bytes), lang=JavaScript, source_type~)
    assert_eq(result.has_errors(), source_type != CommonJs)
    if source_type != CommonJs {
      assert_eq(result.diagnostics().length(), 2)
      assert_eq(result.diagnostics()[0].code, InvalidMetaProperty)
      assert_eq(result.diagnostics()[1].code, UnsupportedSyntax)
      assert_eq(
        result.source().slice(result.diagnostics()[0].span),
        Some(b"new.target"[:]),
      )
      assert_eq(
        result.source().slice(result.diagnostics()[1].span),
        Some(b"return"[:]),
      )
    }
    checks += verify_function_policies(bytes, source_type~)
  }
  assert_eq(checks, 24)
}

///|
test "simple parameter duplicates are allowed only in sloppy Script and CommonJs" {
  let cases : Array[(Bytes, Bool)] = [
    (b"function f(a,a){}", true),
    (b"const f=function(a,a){};", true),
    (b"function f(a,\\u0061){'use\\x20strict';}", true),
    (b"function f(a,a){('use strict');}", true),
    (b"function f(a,a){;'use strict';}", true),
    (b"function f(a,a){const g=function(){'use strict';};with(obj);}", true),
    (b"function f(a,a){'use strict';}", false),
    (b"function f(a,\\u0061){'use strict';}", false),
    (b"function f(a=1,a){}", false),
    (b"function f(a,...a){}", false),
  ]
  for source_type in [@parser.SourceType::Script, Module, CommonJs] {
    for preserve_parens in [false, true] {
      for (bytes, sloppy_valid) in cases {
        let result = @parser.parse(
          input(bytes),
          lang=JavaScript,
          source_type~,
          preserve_parens~,
        )
        assert_eq(
          result.has_errors(),
          source_type == Module || !sloppy_valid,
          msg="\{Repr(bytes)}",
        )
        if result.has_errors() {
          assert_true(
            result.diagnostics().any(d => d.code == DuplicateParameter),
          )
        }
        result.tree.validate()
      }
    }
  }
}

///|
test "ordinary function binding names follow inherited strict and source goals" {
  for
    spelling in [
      "await", "yield", "let", "eval", "arguments", "implements", "a\\u0077ait",
      "\\u0079ield",
    ] {
    for
      text in ["function f(\{spelling}){}", "const f=function \{spelling}(){};"] {
      let bytes = @utf8.encode(text)
      for source_type in [@parser.SourceType::Script, Module, CommonJs] {
        let result = @parser.parse(input(bytes), lang=JavaScript, source_type~)
        assert_eq(result.has_errors(), source_type == Module, msg=text)
        result.tree.validate()
      }
    }
  }
  for
    bytes in [
      b"function f(a=1){'use\\x20strict';}", b"function f(a=1){('use strict');}",
      b"function f(a=1){;'use strict';}", b"function f(a=1){{'use strict';}}",
    ] {
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      let result = @parser.parse(input(bytes), lang=JavaScript, source_type~)
      assert_false(
        result.has_errors(),
        msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
      )
    }
  }
}
