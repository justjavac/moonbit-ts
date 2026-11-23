///|
fn field_body(result : @parser.ParseResult) -> @ast.NodeId raise {
  let declared = result.tree.child_at(result.tree.root(), 0)
  guard result.tree.data(declared) is ClassDeclaration(_, _, body) else {
    fail("expected class declaration")
  }
  body
}

///|
test "fields retain independent exact UTF8 spans raw keys nullable values and Name Reference roles" {
  let bytes = @utf8.encode("class C{x;static #私=ref;[key]=value;}")
  let result = @parser.parse(input(bytes), lang=JavaScript, tokens=true)
  assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
  let tree = result.tree
  tree.validate()
  assert_eq(tree.node_count(), 12)
  assert_eq(tree.extras_count(), 4)
  let ids = Array::makei(12, index => @ast.NodeId::from_index(index).unwrap())
  assert_eq(tree.span(ids[0]), { start: 6, end: 7, })
  assert_eq(tree.identifier_role(ids[0]), Binding)
  assert_eq(tree.data(ids[2]), PropertyDefinition(ids[1], None, false, false))
  assert_eq(
    tree.data(ids[5]),
    PropertyDefinition(ids[3], Some(ids[4]), false, true),
  )
  assert_eq(
    tree.data(ids[8]),
    PropertyDefinition(ids[6], Some(ids[7]), true, false),
  )
  assert_eq(tree.span(ids[2]), { start: 8, end: 10, })
  assert_eq(tree.span(ids[5]), { start: 10, end: 26, })
  assert_eq(tree.span(ids[8]), { start: 26, end: 38, })
  assert_eq(tree.span(ids[9]), { start: 7, end: 39, })
  assert_eq(tree.span(ids[10]), { start: 0, end: 39, })
  for
    (index, start, end, raw) in [
      (1, 8, 9, "x"),
      (3, 17, 21, "#私"),
      (4, 22, 25, "ref"),
      (6, 27, 30, "key"),
      (7, 32, 37, "value"),
    ] {
    assert_eq(tree.span(ids[index]), { start, end, })
    assert_eq(tree.raw_text(ids[index]), @utf8.encode(raw)[:])
  }
  assert_eq(tree.identifier_role(ids[1]), Name)
  for index in [4, 6, 7] {
    assert_eq(tree.identifier_role(ids[index]), Reference)
  }
  for index, child in [ids[2], ids[5], ids[8]] {
    assert_eq(tree.child_at(ids[9], index), child)
  }
  assert_eq(tree.child_at(ids[5], 0), ids[3])
  assert_eq(tree.child_at(ids[5], 1), ids[4])
  let map = @source.LineMap(result.source())
  assert_eq(map.position(21).utf16_offset, 19)
  assert_eq(map.position(26).utf16_offset, 24)
  let mut private_token : @lexer.Token? = None
  for token in result.tokens() {
    if token.kind == PrivateIdentifier {
      private_token = Some(token)
    }
  }
  guard private_token is Some(private) else {
    fail("private field token missing")
  }
  assert_eq(private.identifier_text(result.source()), @utf8.encode("私")[:])
}

///|
test "field forms use ordered nullable payloads for every static computed and literal key family" {
  let keys = [
    ("yield", @ast.NodeKind::Identifier),
    ("\\u0061wait", Identifier),
    ("#private", PrivateIdentifier),
    ("#\\u79c1", PrivateIdentifier),
    ("'name'", StringLiteral),
    ("0xff", NumericLiteral),
    ("1_000n", BigIntLiteral),
  ]
  let mut checks = 0
  for (raw, kind) in keys {
    for is_static in [false, true] {
      for initialized in [false, true] {
        let prefix = if is_static { "static " } else { "" }
        let suffix = if initialized { "=reference" } else { "" }
        let bytes = @utf8.encode("class C{\{prefix}\{raw}\{suffix};}")
        let result = @parser.parse(input(bytes), lang=JavaScript, tokens=true)
        assert_false(
          result.has_errors(),
          msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
        )
        let tree = result.tree
        tree.validate()
        let body = field_body(result)
        assert_eq(tree.child_count(body), 1)
        let field = tree.child_at(body, 0)
        guard tree.data(field)
          is PropertyDefinition(key, value, false, static_bit) else {
          fail("field form changed")
        }
        assert_eq(static_bit, is_static)
        assert_eq(tree.kind(key), kind)
        assert_eq(tree.raw_text(key), @utf8.encode(raw)[:])
        assert_eq(value is Some(_), initialized)
        if kind == Identifier {
          assert_eq(tree.identifier_role(key), Name)
        }
        if value is Some(value) {
          assert_eq(tree.raw_text(value), b"reference")
          assert_eq(tree.identifier_role(value), Reference)
        }
        assert_eq(tree.child_count(field), if initialized { 2 } else { 1 })
        checks += 1
      }
    }
  }
  assert_eq(checks, 28)
  println("class-field-key-forms combinations=28")
}

///|
test "class field grammar distinguishes static ASI prefixes continuations and local initializer rules" {
  let valid : Array[Bytes] = [
    b"class C{x;}", b"class C{x=1;y=x+2;}", b"class C{#x;static #y=1;}", b"class C{static;static=1;static static;static [key]=1;}",
    b"class C{async;get;set;accessor;static async;static get;static set;static accessor;}",
    b"class C{x\ny\nz=1\nw}", b"class C{x\r\ny\rx=1\ny}", b"class C{static\nx=1;async\ny=2;accessor\nz=3;}",
    b"class C{st\\u0061tic;st\\u0061tic=1;}", b"class C{[key];[(a,b)]=value;[key in map]=value in table;}",
    b"class C{'x'=1;1=2;1n=3;}", b"class C{constructorKey=1;static prototypeKey=2;static #prototype=3;}",
    b"class C{['constructor']=1;static ['prototype']=2;}", b"class C{x=new.target;y=()=>new.target;}",
    b"class C{x=super.value;y=()=>super.value;static z=super[key];}", b"class C{x=function(){return arguments;};y={m(){return arguments;}};}",
    b"class C{x=()=>function(){return arguments;};y=({arguments:1}).arguments;}",
    b"class C{arguments=1;[arguments]=1;}", b"class C{x=function(){return class{[arguments]=1;};};}",
    b"class C{x=a\n(b);y=a\n[b];z=a\n+ b;w=a\n`tag`;}", b"class C{x=a++\ny=1;}",
    b"class C{x=a--\ny=1;}", b"class C{x=/a/u;y=`a${value}`;z=()=>({value});}", b"class C{x=({key:1});y=[...list];z=async()=>await value;}",
    b"class C{x=function*(){yield value;};y=async function(){return await value;};}",
    b"class C{x=class{y=1;};static z=new(class{value=2;})();}", b"for(let C=class{[key in map]=value in table;};;){break;}",
    b"const o={m(){return class{[super.key]=()=>super.value;};}};", b"async function f(){class C{[await key]=1;x=async()=>await value;}}",
    b"function* f(){class C{[yield key]=1;x=function*(){yield value;};}}", b"class C{x=`a${{y:1}.y}b`;}debugger;",
    b"class C extends (a+b){x;}debugger;",
  ]
  let invalid : Array[(Bytes, @diagnostics.Code)] = [
    (b"class C{x y;}", ExpectedToken),
    (b"class C{x,y;}", ExpectedToken),
    (b"class C{x=1,y=2;}", ExpectedToken),
    (b"class C{[a,b]=1;}", ExpectedToken),
    (b"class C{x=a\n++b;}", UnsupportedSyntax),
    (b"class C{x=a\n--b;}", UnsupportedSyntax),
    (b"class C{x=;y=2;}", ExpectedExpression),
    (b"class C{[]=1;}", ExpectedExpression),
    (b"class C{constructor;}", InvalidClassField),
    (b"class C{static constructor=1;}", InvalidClassField),
    (b"class C{'constructor'=1;}", InvalidClassField),
    (b"class C{constr\\u0075ctor;}", InvalidClassField),
    (b"class C{'constr\\u0075ctor';}", InvalidClassField),
    (b"class C{#constructor;}", InvalidClassField),
    (b"class C{static #constr\\u0075ctor;}", InvalidClassField),
    (b"class C{static prototype;}", InvalidClassField),
    (b"class C{static 'protot\\u0079pe'=1;}", InvalidClassField),
    (b"class C{x=arguments;}", InvalidFieldArguments),
    (b"class C{x=arg\\u0075ments;}", InvalidFieldArguments),
    (b"class C{x=()=>arguments;}", InvalidFieldArguments),
    (b"class C{x=async()=>arguments;}", InvalidFieldArguments),
    (b"class C{x=({arguments});}", InvalidFieldArguments),
    (b"class C{x=({arguments=1});}", InvalidFieldArguments),
    (b"class C{x=({[arguments](){}});}", InvalidFieldArguments),
    (b"class C{x=class{[arguments]=1;};}", InvalidFieldArguments),
    (b"class C{x=`${arguments}`;}", InvalidFieldArguments),
    (b"class C{x=super();}", InvalidSuperCall),
    (b"class C{x=()=>super();}", InvalidSuperCall),
    (b"class C{x=function(){return super.value;};}", InvalidSuperProperty),
    (b"class C{x=eval=1;}", InvalidAssignmentTarget),
    (b"class C{x=077;}", InvalidNumber),
    (b"class C{x='\\1';}", InvalidStringEscape),
    (b"class C{x=yield;}", ExpectedExpression),
    (b"class C{x=()=>{break;};}", InvalidJumpTarget),
    (b"class C{m(){}}", UnsupportedSyntax),
    (b"class C{static(){}}", UnsupportedSyntax),
    (b"class C{static{}}", UnsupportedSyntax),
    (b"class C{get x(){}}", UnsupportedSyntax),
    (b"class C{set x(v){}}", UnsupportedSyntax),
    (b"class C{async x(){}}", UnsupportedSyntax),
    (b"class C{accessor x=1;}", UnsupportedSyntax),
    (b"class C{*m(){}}", UnsupportedSyntax),
  ]
  let mut policies = 0
  for source_type in [@parser.SourceType::Script, Module, CommonJs] {
    for bytes in valid {
      let result = @parser.parse(input(bytes), lang=JavaScript, source_type~)
      assert_false(
        result.has_errors(),
        msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
      )
      policies += verify_expression_modes(bytes, source_type~)
    }
    for (bytes, code) in invalid {
      let result = @parser.parse(input(bytes), lang=JavaScript, source_type~)
      assert_true(
        result.diagnostics().any(d => d.code == code),
        msg="\{Repr(bytes)} expected=\{Repr(code)} actual=\{Repr(result.diagnostics())}",
      )
      policies += verify_expression_modes(bytes, source_type~)
    }
  }
  assert_eq(policies, (valid.length() + invalid.length()) * 3 * 8)
  println(
    "class-field-matrix valid=\{valid.length()} invalid=\{invalid.length()} policies=\{policies}",
  )
}

///|
test "field await identifiers depend on source goal while initializers reset async and generator frames" {
  for source_type in [@parser.SourceType::Script, Module, CommonJs] {
    for
      bytes in [
        b"class C{x=await+1;}", b"async function f(){class C{x=await+1;}}", b"function* f(){class C{x=await+1;}}",
      ] {
      let result = @parser.parse(input(bytes), lang=JavaScript, source_type~)
      assert_eq(
        result.has_errors(),
        source_type == Module,
        msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
      )
      result.tree.validate()
      if source_type != Module {
        assert_false(
          Array::makei(result.tree.node_count(), index => {
            @ast.NodeId::from_index(index).unwrap()
          }).any(id => result.tree.kind(id) == AwaitExpression),
        )
      }
    }
  }
  for
    (bytes, code) in [
      (
        b"async function f(a=class{[await key]=1;}){}",
        @diagnostics.Code::AwaitInParameters,
      ),
      (b"function* f(a=class{[yield key]=1;}){}", YieldInParameters),
      (
        b"async function f(){const g=(a=class{[await key]=1;})=>a;}",
        AwaitInParameters,
      ),
      (
        b"function* f(){const g=(a=class{[yield key]=1;})=>a;}",
        YieldInParameters,
      ),
    ] {
    for preserve_parens in [false, true] {
      let result = @parser.parse(
        input(bytes),
        lang=JavaScript,
        preserve_parens~,
      )
      assert_true(
        result.diagnostics().any(d => d.code == code),
        msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
      )
      result.tree.validate()
    }
  }
  for
    bytes in [
      b"async function f(a=class{x=await+1;}){}", b"async function f(){const g=(a=class{x=await+1;})=>a;}",
      b"function* f(){const g=(a=class{x=function*(){yield key;};})=>a;}", b"async function f(){const g=(a=class{[async()=>await key]=1;x=async()=>await value;})=>a;}",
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
}
