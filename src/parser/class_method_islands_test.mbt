///|
test "method keys inherit source goal while function defaults bodies and nested classes own their permissions" {
  for source_type in [@parser.SourceType::Script, Module, CommonJs] {
    for
      bytes in [
        b"class C{m(await){return await+1;}}", b"async function f(){class C{m(await){return await+1;}}}",
        b"function* f(){class C{m(await){return await+1;}}}",
      ] {
      let parsed = @parser.parse(input(bytes), lang=JavaScript, source_type~)
      assert_eq(
        parsed.has_errors(),
        source_type == Module,
        msg="\{Repr(bytes)} \{Repr(parsed.diagnostics())}",
      )
      parsed.tree.validate()
    }
    let target = @parser.parse(
      input(b"class C{[new.target](){return new.target;}}"),
      lang=JavaScript,
      source_type~,
    )
    assert_eq(target.has_errors(), source_type != CommonJs)
    target.tree.validate()
    for
      bytes in [
        b"class C{x=class{m(){return arguments;}};}", b"class C{x=class{get x(){return arguments;}set x(v){this.v=arguments;}};}",
        b"class C{x=class{async m(){return arguments;}*n(){yield arguments;}};}",
      ] {
      let parsed = @parser.parse(input(bytes), lang=JavaScript, source_type~)
      assert_false(
        parsed.has_errors(),
        msg="\{Repr(bytes)} \{Repr(parsed.diagnostics())}",
      )
      parsed.tree.validate()
    }
    let field = @parser.parse(
      input(b"class C{x=class{[arguments](){return arguments;}};}"),
      lang=JavaScript,
      source_type~,
    )
    assert_true(field.diagnostics().any(d => d.code == InvalidFieldArguments))
    assert_eq(
      field.diagnostics().filter(d => d.code == InvalidFieldArguments).length(),
      1,
    )
    field.tree.validate()
  }
}

///|
test "arrow cover parameter checks include method computed keys and skip method formals and bodies" {
  let invalid : Array[(Bytes, @diagnostics.Code)] = [
    (
      b"async function f(a=class{[await key](){return value;}}){}",
      AwaitInParameters,
    ),
    (b"function* f(a=class{[yield key](){return value;}}){}", YieldInParameters),
    (
      b"async function f(){const g=(a=class{[await key](){return value;}})=>a;}",
      AwaitInParameters,
    ),
    (
      b"function* f(){const g=(a=class{[yield key](){return value;}})=>a;}",
      YieldInParameters,
    ),
    (
      b"async function f(){const g=async(a=class{[await key](){return value;}})=>a;}",
      AwaitInParameters,
    ),
  ]
  let valid : Array[Bytes] = [
    b"async function f(a=class{async m(){return await value;}}){}", b"function* f(a=class{*m(){yield value;}}){}",
    b"async function f(){const g=(a=class{async m(){return await value;}})=>a;}",
    b"function* f(){const g=(a=class{*m(){yield value;}})=>a;}", b"async function f(){const g=(a=class{[async()=>class{[await key](){return value;}}](){}})=>a;}",
    b"class C extends B{constructor(x=class{[super()](){return super.value;}}){super();}}",
  ]
  let mut checks = 0
  for tokens in [false, true] {
    for preserve_parens in [false, true] {
      for (bytes, code) in invalid {
        let parsed = @parser.parse(
          input(bytes),
          lang=JavaScript,
          source_type=Script,
          tokens~,
          preserve_parens~,
        )
        assert_true(
          parsed.diagnostics().any(d => d.code == code),
          msg="\{Repr(bytes)} \{Repr(parsed.diagnostics())}",
        )
        parsed.tree.validate()
        checks += 1
      }
      for bytes in valid {
        let parsed = @parser.parse(
          input(bytes),
          lang=JavaScript,
          source_type=Script,
          tokens~,
          preserve_parens~,
        )
        assert_false(
          parsed.has_errors(),
          msg="\{Repr(bytes)} \{Repr(parsed.diagnostics())}",
        )
        parsed.tree.validate()
        checks += 1
      }
    }
  }
  assert_eq(checks, 44)
  println("class-method-parameter-islands policies=44")
}

///|
test "escaped class modifiers are ordinary names and ASI fields before following methods" {
  for raw in ["st\\u0061tic", "a\\u0073ync", "g\\u0065t", "s\\u0065t"] {
    let bytes = @utf8.encode("class C{\{raw}\nm(){}}")
    let parsed = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Script,
    )
    assert_false(
      parsed.has_errors(),
      msg="\{raw}: \{Repr(parsed.diagnostics())}",
    )
    parsed.tree.validate()
    let body = field_body(parsed)
    assert_eq(parsed.tree.child_count(body), 2)
    let field = parsed.tree.child_at(body, 0)
    guard parsed.tree.data(field) is PropertyDefinition(key, None, false, false) else {
      fail("escaped modifier did not remain a field")
    }
    assert_eq(parsed.tree.raw_text(key), @utf8.encode(raw)[:])
    assert_eq(parsed.tree.identifier_role(key), Name)
    assert_eq(parsed.tree.kind(parsed.tree.child_at(body, 1)), MethodDefinition)
    let named = @parser.parse(
      input(@utf8.encode("class C{\{raw}(){}}")),
      lang=JavaScript,
      source_type=Script,
    )
    assert_false(named.has_errors(), msg="\{Repr(named.diagnostics())}")
    guard named.tree.data(named.tree.child_at(field_body(named), 0))
      is MethodDefinition(_, _, Method, false, false) else {
      fail("escaped method name became a modifier")
    }
  }
}
