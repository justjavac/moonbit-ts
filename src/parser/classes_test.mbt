///|
test "class headers use strict bindings and complete LHS heritage across goals and table policies" {
  let valid : Array[Bytes] = [
    b"class C{}", b"class C{; ;}", b"class C extends B{}", b"const C=class{};", b"const C=class Named{};",
    b"const C=class extends B{};", b"class C extends null{}", b"class C extends base.Constructor{}",
    b"class C extends base[key]{}", b"class C extends factory(1).Constructor{}",
    b"class C extends new Base(){}", b"class C extends new Base{}", b"class C extends Base?.Constructor{}",
    b"class C extends (a+b){}", b"class C extends (a?b:c){}", b"class C extends (a,b){}",
    b"class C extends (a=b){}", b"class C extends (a in b){}", b"class C extends (a=>a){}",
    b"class C extends async function(){}{}", b"class C extends function(){}{}", b"class C extends class D{}{}",
    b"const x=(class{}).name;", b"const x=(class{})(value);", b"const x=new (class{})();",
    b"const x=()=>class{};", b"const x=[class{},class D{}];", b"const x={C:class{}};",
    b"function f(a=class extends new.target{}){return class{};}", b"async function f(){return class extends (await Base){};}",
    b"function* f(){return class extends (yield Base){};}", b"const o={m(){return class extends super.Base{};}};",
  ]
  let invalid : Array[(Bytes, @diagnostics.Code)] = [
    (b"class{}", InvalidBindingIdentifier),
    (b"class extends B{}", InvalidBindingIdentifier),
    (b"class eval{}", InvalidBindingIdentifier),
    (b"const C=class arguments{};", InvalidBindingIdentifier),
    (b"class yield{}", InvalidBindingIdentifier),
    (b"class implements{}", InvalidBindingIdentifier),
    (b"class let{}", InvalidBindingIdentifier),
    (b"class \\u0065val{}", InvalidBindingIdentifier),
    (b"class C extends a+b{}", ExpectedToken),
    (b"class C extends a?b:c{}", ExpectedToken),
    (b"class C extends a=>a{}", ExpectedToken),
    (b"class C extends async()=>B{}", ExpectedToken),
    (b"class C extends !a{}", ExpectedExpression),
    (b"class C extends ++a{}", ExpectedExpression),
    (b"class C extends a++{}", ExpectedToken),
    (b"class C extends #x{}", InvalidPrivateName),
    (b"if(x)class C{}", UnexpectedToken),
    (b"label:class C{}", UnexpectedToken),
    (b"while(x)class C{}", UnexpectedToken),
    (b"class C{*m(){}}", UnsupportedSyntax),
    (b"class C{m(){}}", UnsupportedSyntax),
    (b"class C{static{}}", UnsupportedSyntax),
    (b"class C extends;", ExpectedExpression),
    (b"class C", ExpectedToken),
    (b"class C extends function(a,a){}{}", DuplicateParameter),
    (b"class C extends (function(eval){}){}", InvalidBindingIdentifier),
    (b"class C extends ('\\1'){}", InvalidStringEscape),
    (b"class C extends (077){}", InvalidNumber),
    (b"(class{})=value;", InvalidAssignmentTarget),
  ]
  let mut checked = 0
  for source_type in [@parser.SourceType::Script, Module, CommonJs] {
    for bytes in valid {
      let result = @parser.parse(input(bytes), lang=JavaScript, source_type~)
      assert_false(
        result.has_errors(),
        msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
      )
      checked += verify_expression_modes(bytes, source_type~)
    }
    for (bytes, code) in invalid {
      let result = @parser.parse(input(bytes), lang=JavaScript, source_type~)
      assert_true(
        result.diagnostics().any(d => d.code == code),
        msg="\{Repr(bytes)} expected=\{Repr(code)} actual=\{Repr(result.diagnostics())}",
      )
      checked += verify_expression_modes(bytes, source_type~)
    }
  }
  assert_eq(checked, (valid.length() + invalid.length()) * 3 * 8)
  println(
    "class-header-matrix valid=\{valid.length()} invalid=\{invalid.length()} policies=\{checked}",
  )
}

///|
test "class names heritage and body have independent exact byte spans roles and nullable fields" {
  let bytes = @utf8.encode("class 𝒞 extends 基{}")
  let source = input(bytes)
  let result = @parser.parse(source, lang=JavaScript, tokens=true)
  assert_false(result.has_errors())
  let tree = result.tree
  tree.validate()
  assert_eq(tree.node_count(), 5)
  let name = @ast.NodeId::from_index(0).unwrap()
  let base = @ast.NodeId::from_index(1).unwrap()
  let body = @ast.NodeId::from_index(2).unwrap()
  let declared = tree.child_at(tree.root(), 0)
  assert_eq(tree.data(declared), ClassDeclaration(Some(name), Some(base), body))
  assert_eq(tree.span(declared), { start: 0, end: bytes.length(), })
  assert_eq(tree.span(name), { start: 6, end: 10, })
  assert_eq(tree.span(base), { start: 19, end: 22, })
  assert_eq(tree.span(body), { start: 22, end: 24, })
  assert_eq(tree.identifier_role(name), Binding)
  assert_eq(tree.identifier_role(base), Reference)
  assert_eq(tree.raw_text(name), @utf8.encode("𝒞")[:])
  for index, expected in [name, base, body] {
    assert_eq(tree.child_at(declared, index), expected)
  }
  assert_eq(@source.LineMap(source).position(10).utf16_offset, 8)
  assert_eq(@source.LineMap(source).position(22).utf16_offset, 18)
  assert_eq(tree.flags(declared), 0U)
  let anonymous = @parser.parse(
    input(b"(class{});"),
    lang=JavaScript,
    preserve_parens=false,
  )
  guard anonymous.tree.data(primary(anonymous))
    is ClassExpression(None, None, empty_body) else {
    fail("anonymous class nullability changed")
  }
  assert_eq(anonymous.tree.child_count(empty_body), 0)
}

///|
test "class strictness is local and await yield new target and home object stay caller parameterized" {
  for
    bytes in [
      b"class C{};with(obj);eval=1;077;", b"class C extends (class D{}){};with(obj);",
    ] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Script,
    )
    assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
  }
  for
    bytes in [
      b"class await{}", b"const C=class await{};", b"class C extends await{}",
    ] {
    let sloppy = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Script,
    )
    assert_false(
      sloppy.has_errors(),
      msg="\{Repr(bytes)} \{Repr(sloppy.diagnostics())}",
    )
    assert_true(
      @parser.parse(input(bytes), lang=JavaScript, source_type=Module).has_errors(),
    )
  }
  for
    (bytes, goal, code) in [
      (
        b"class C extends new.target{}",
        @parser.SourceType::Script,
        @diagnostics.Code::InvalidMetaProperty,
      ),
      (b"class C extends super.Base{}", Script, InvalidSuperProperty),
      (b"class C extends (await Base){}", Script, ExpectedToken),
      (b"async function f(){class await{}}", Script, InvalidBindingIdentifier),
      (
        b"async function f(){return class await{};}",
        Script,
        InvalidBindingIdentifier,
      ),
      (
        b"async function f(){const g=()=>class extends (await Base){};}",
        Script,
        ExpectedToken,
      ),
      (
        b"async function f(a=class extends (await Base){}){}",
        Script,
        AwaitInParameters,
      ),
      (
        b"function* f(a=class extends (yield Base){}){}",
        Script,
        YieldInParameters,
      ),
      (
        b"async function f(){const g=(a=class extends (await Base){})=>a;}",
        Script,
        AwaitInParameters,
      ),
      (
        b"function* f(){const g=(a=class extends (yield Base){})=>a;}",
        Script,
        YieldInParameters,
      ),
      (
        b"const o={m(){function f(){return class extends super.Base{};}}};",
        Script,
        InvalidSuperProperty,
      ),
    ] {
    let result = @parser.parse(input(bytes), lang=JavaScript, source_type=goal)
    assert_true(
      result.diagnostics().any(d => d.code == code),
      msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
    )
    result.tree.validate()
  }
  for
    bytes in [
      b"class C extends new.target{}", b"class C extends (await Base){}",
    ] {
    let goal : @parser.SourceType = if bytes == b"class C extends new.target{}" {
      CommonJs
    } else {
      Module
    }
    assert_false(
      @parser.parse(input(bytes), lang=JavaScript, source_type=goal).has_errors(),
    )
  }
  for
    bytes in [
      b"async function f(){const g=(a=class extends (async()=>await Base){})=>a;}",
      b"function* f(){const g=(a=class extends (function*(){yield Base;}){})=>a;}",
    ] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Script,
    )
    assert_false(
      result.has_errors(),
      msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
    )
    result.tree.validate()
  }
  for
    (bytes, span) in [
      (b"class yield{}", @source.Span::{ start: 6, end: 11, }),
      (b"class \\u0065val{}", { start: 6, end: 15, }),
    ] {
    let result = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Script,
    )
    assert_eq(result.diagnostics().length(), 1)
    assert_eq(result.diagnostics()[0].code, InvalidBindingIdentifier)
    assert_eq(result.diagnostics()[0].span, span)
  }
}

///|
test "class heritage restores plus In inside grouping brackets and arguments of NoIn initializers" {
  let valid : Array[Bytes] = [
    b"for(let C=class extends (a in b){};;){break;}", b"for(let C=class extends base[a in b]{};;){break;}",
    b"for(let C=class extends new Base(a in b){};;){break;}", b"for(let C=class extends ((a,b)=>a){};;){break;}",
  ]
  for goal in [@parser.SourceType::Script, Module, CommonJs] {
    for bytes in valid {
      let result = @parser.parse(
        input(bytes),
        lang=JavaScript,
        source_type=goal,
      )
      assert_false(
        result.has_errors(),
        msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
      )
      assert_eq(verify_expression_modes(bytes, source_type=goal), 8)
    }
    let invalid = b"for(let C=class extends a in b{};;){}"
    assert_true(
      @parser.parse(input(invalid), lang=JavaScript, source_type=goal).has_errors(),
    )
    assert_eq(verify_expression_modes(invalid, source_type=goal), 8)
  }
}
