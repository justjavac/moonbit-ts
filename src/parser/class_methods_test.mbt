///|
test "class methods retain independent exact UTF8 method function key body spans and roles" {
  let bytes = @utf8.encode(
    "class C{m(x){return x;}static #私(){return 1;}[key](){return 2;}}",
  )
  assert_eq(bytes.length(), 66)
  let result = @parser.parse(input(bytes), lang=JavaScript, tokens=true)
  assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
  let tree = result.tree
  tree.validate()
  assert_eq(tree.node_count(), 23)
  assert_eq(tree.extras_count(), 32)
  let ids = Array::makei(23, index => @ast.NodeId::from_index(index).unwrap())
  for
    (index, start, end) in [
      (0, 6, 7),
      (1, 8, 9),
      (2, 10, 11),
      (3, 20, 21),
      (4, 13, 22),
      (5, 12, 23),
      (6, 9, 23),
      (7, 8, 23),
      (8, 30, 34),
      (9, 44, 45),
      (10, 37, 46),
      (11, 36, 47),
      (12, 34, 47),
      (13, 23, 47),
      (14, 48, 51),
      (15, 62, 63),
      (16, 55, 64),
      (17, 54, 65),
      (18, 52, 65),
      (19, 47, 65),
      (20, 7, 66),
      (21, 0, 66),
      (22, 0, 66),
    ] {
    assert_eq(tree.span(ids[index]), { start, end, })
  }
  for
    (element, key, function, computed, is_static) in [
      (7, 1, 6, false, false),
      (13, 8, 12, false, true),
      (19, 14, 18, true, false),
    ] {
    assert_eq(
      tree.data(ids[element]),
      MethodDefinition(ids[key], ids[function], Method, computed, is_static),
    )
    assert_eq(tree.child_count(ids[element]), 2)
    assert_eq(tree.child_at(ids[element], 0), ids[key])
    assert_eq(tree.child_at(ids[element], 1), ids[function])
  }
  for (function, body, count) in [(6, 5, 1), (12, 11, 0), (18, 17, 0)] {
    guard tree.data(ids[function])
      is FunctionExpression(None, types, parameters, None, block) else {
      fail("method value is not an anonymous function")
    }
    assert_eq(types.length(), 0)
    assert_eq(parameters.length(), count)
    assert_eq(block, ids[body])
    assert_eq(tree.child_count(ids[function]), count + 1)
  }
  for index, element in [ids[7], ids[13], ids[19]] {
    assert_eq(tree.child_at(ids[20], index), element)
  }
  assert_eq(tree.identifier_role(ids[0]), Binding)
  assert_eq(tree.identifier_role(ids[1]), Name)
  assert_eq(tree.identifier_role(ids[2]), Binding)
  assert_eq(tree.identifier_role(ids[3]), Reference)
  assert_eq(tree.identifier_role(ids[14]), Reference)
  assert_eq(tree.raw_text(ids[8]), @utf8.encode("#私")[:])
  let map = @source.LineMap(result.source())
  assert_eq(map.position(34).utf16_offset, 32)
  assert_eq(map.position(66).utf16_offset, 64)
  assert_true(
    result
    .tokens()
    .any(token => {
      token.kind == PrivateIdentifier && token.span == { start: 30, end: 34, }
    }),
  )
}

///|
test "class key and method forms retain computed static suspension and accessor metadata" {
  let keys : Array[(String, @ast.NodeKind, Bool)] = [
    ("yield", Identifier, false),
    ("\\u0061wait", Identifier, false),
    ("#private", PrivateIdentifier, false),
    ("#\\u79c1", PrivateIdentifier, false),
    ("'name'", StringLiteral, false),
    ("0xff", NumericLiteral, false),
    ("1_000n", BigIntLiteral, false),
    ("[key]", Identifier, true),
    ("[(left,right)]", SequenceExpression, true),
  ]
  let forms : Array[(String, String, @ast.MethodKind, UInt32, Int32)] = [
    ("", "(value){return value;}", Method, 0U, 1),
    ("get ", "(){return 1;}", Get, 0U, 0),
    ("set ", "(value){this.x=value;}", Set, 0U, 1),
    ("async ", "(value){return await value;}", Method, @ast.ASYNC, 1),
    ("*", "(value){yield value;}", Method, @ast.GENERATOR, 1),
    (
      "async *",
      "(value){yield await value;}",
      Method,
      @ast.ASYNC | @ast.GENERATOR,
      1,
    ),
  ]
  let mut checks = 0
  for (raw, key_kind, computed) in keys {
    for is_static in [false, true] {
      for (prefix, suffix, form, flags, count) in forms {
        let modifier = if is_static { "static " } else { "" }
        let source = "class C{\{modifier}\{prefix}\{raw}\{suffix}}"
        let bytes = @utf8.encode(source)
        let parsed = @parser.parse(
          input(bytes),
          lang=JavaScript,
          tokens=true,
          preserve_parens=false,
        )
        assert_false(
          parsed.has_errors(),
          msg="\{source}: \{Repr(parsed.diagnostics())}",
        )
        let tree = parsed.tree
        tree.validate()
        let body = field_body(parsed)
        assert_eq(tree.child_count(body), 1)
        let element = tree.child_at(body, 0)
        guard tree.data(element)
          is MethodDefinition(key, function, actual, computed_bit, static_bit) else {
          fail("method form changed")
        }
        assert_eq(actual, form)
        assert_eq(computed_bit, computed)
        assert_eq(static_bit, is_static)
        assert_eq(tree.kind(key), key_kind)
        assert_eq(tree.flags(function), flags)
        assert_eq(tree.flags(element), 0U)
        assert_eq(tree.span(element), { start: 8, end: bytes.length() - 1, })
        let function_start = 8 + @utf8.encode(modifier + prefix + raw).length()
        assert_eq(tree.span(function), {
          start: function_start,
          end: bytes.length() - 1,
        })
        if key_kind == Identifier {
          assert_eq(
            tree.identifier_role(key),
            if computed {
              Reference
            } else {
              Name
            },
          )
        }
        if !computed {
          assert_eq(tree.raw_text(key), @utf8.encode(raw)[:])
        }
        guard tree.data(function)
          is FunctionExpression(None, types, parameters, None, block) else {
          fail("method value form changed")
        }
        assert_eq(types.length(), 0)
        assert_eq(parameters.length(), count)
        assert_eq(tree.kind(block), Block)
        if count == 1 {
          assert_eq(tree.identifier_role(tree.list_at(parameters, 0)), Binding)
        }
        assert_eq(tree.child_at(element, 0), key)
        assert_eq(tree.child_at(element, 1), function)
        checks += 1
      }
    }
  }
  assert_eq(checks, 108)
  println("class-method-key-forms combinations=108")
}

///|
test "class method grammar covers constructors accessors suspension strict frames and lexical super" {
  let valid : Array[Bytes] = [
    b"class C{m(){return 1;}}", b"class C{constructor(){}m(a=1,...rest){return [a,rest];}}",
    b"class C extends Base{constructor(x=super.value){super(x);}m(){return super.value;}}",
    b"class C extends Base{constructor(){(()=>super())();}m(){return ()=>super.value;}}",
    b"class C extends Base{constructor(x=(()=>super())()){super();}}", b"class C{constructor(x=new.target){return ()=>new.target;}m(x=super.value){return arguments;}}",
    b"class C{static m(){return super.value;}static constructor(){return new.target;}}",
    b"class C{static async constructor(){return await value;}static *constructor(){yield value;}}",
    b"class C{['constructor'](){}async ['constructor'](){await value;}static get constructor(){return 1;}}",
    b"class C{'constructor'(){}m\\u0065thod(){return new.target;}}", b"class C{c\\u006fnstructor(){}m(){return 1;}}",
    b"class C{'c\\u006fnstructor'(){}m(){return 1;}}", b"class C{get x(){return this.x;}set x(v){this.x=v;}}",
    b"class C{static get x(){return 1;}static set x({v}=obj){this.x=v;}}", b"class C{set x([v]=list){this.x=v;}get #x(){return 1;}set #x(v){}}",
    b"class C{async m(a=1){return await a;}}", b"class C{*m(a){yield a;yield* values;}}",
    b"class C{async *m(){yield await value;for await(const x of values){yield x;}}}",
    b"class C{#m(){return 1;}static #n(){return 2;}static async *#p(){yield await value;}}",
    b"class C{[key](x){return x;}static [name](){return super.value;}}", b"class C{'m'(){return 1;}1(){return 2;}1n(){return 3;}}",
    b"class C{static(){return 1;}async(){return 2;}get(){return 3;}set(){return 4;}}",
    b"class C{*get(){yield 1;}async set(){await value;}static static(){}}", b"class C{async\nx(){}get\ny(){}set\nz(v){}static\nw(){}}",
    b"class C{x\nm(){return this.x;}static y=2;static n(){return this.y;}#z=3;#p(){return this.#z;}}",
    b"async function f(){class C{[await key](){return 1;}async m(){return await value;}}}",
    b"function* f(){class C{[yield key](){return 1;}*m(){yield value;}}}", b"function f(){class C{[new.target](){return ()=>new.target;}}}",
    b"const o={m(){return class{[super.key](){return ()=>super.value;}};}};", b"class C{m(){return function(){return arguments;};}n(){return {m(){return super.value;}};}}",
    b"const C=class extends Base{constructor(...args){super(...args);}get value(){return super.value;}};",
    b"class C{m({x}=map,[y]=list,...z){return [x,y,z];}n(x=async()=>await value){return x;}}",
    b"class C{m(){function* g(){yield value;}return g;}async n(){return function(){return arguments;};}}",
    b"class C{m(){outer:while(x){break outer;}}n(){while(x){continue;}}}", b"class C{m(){}m(){}get m(){return 1;}set m(v){}}",
    b"class C{get prototype(){return 1;}static #prototype(){return 1;}arguments(){return arguments;}}",
    b"class C{m(){return class{constructor(){}n(){return super.value;}};}}", b"class C extends null{constructor(){super();}}",
    b"for(let C=class{[key in map](){return value in table;}};;){break;}", b"class C{m(a=1){'custom';return a;}n(a){'use strict';return a;}}",
  ]
  let invalid : Array[(Bytes, @diagnostics.Code)] = [
    (b"class C{async constructor(){}}", InvalidConstructor),
    (b"class C{*constructor(){}}", InvalidConstructor),
    (b"class C{async *constructor(){}}", InvalidConstructor),
    (b"class C{get constructor(){}}", InvalidConstructor),
    (b"class C{set constructor(v){}}", InvalidConstructor),
    (b"class C{constructor(){}constructor(){}}", DuplicateConstructor),
    (b"class C{'constructor'(){}c\\u006fnstructor(){}}", DuplicateConstructor),
    (b"class C{#constructor(){}}", InvalidClassMethod),
    (b"class C{get #constructor(){}}", InvalidClassMethod),
    (b"class C{static prototype(){}}", InvalidClassMethod),
    (b"class C{static 'pr\\u006ftotype'(){}}", InvalidClassMethod),
    (b"class C{static get prototype(){}}", InvalidClassMethod),
    (b"class C{get x(v){}}", InvalidAccessorParameters),
    (b"class C{set x(){}}", InvalidAccessorParameters),
    (b"class C{set x(a,b){}}", InvalidAccessorParameters),
    (b"class C{set x(...rest){}}", InvalidAccessorParameters),
    (b"class C{m(a,a){}}", DuplicateParameter),
    (b"class C{m({x},x){}}", DuplicateParameter),
    (b"class C{m(eval){}}", InvalidBindingIdentifier),
    (b"class C{m(arguments){}}", InvalidBindingIdentifier),
    (b"class C{m(...rest=1){}}", InvalidParameter),
    (b"class C{m(...rest,){}}", InvalidParameter),
    (b"class C{m(a=1){'use strict';}}", StrictNonSimpleParameters),
    (b"class C{m(){with(x){}}}", StrictWith),
    (b"class C{m(){delete x;}}", InvalidDelete),
    (b"class C{m(){return 010;}}", InvalidNumber),
    (b"class C{m(){return '\\1';}}", InvalidStringEscape),
    (b"class C{constructor(){super();}}", InvalidSuperCall),
    (b"class C{m(){super();}}", InvalidSuperCall),
    (b"class C extends Base{m(){super();}}", InvalidSuperCall),
    (b"class C extends Base{static constructor(){super();}}", InvalidSuperCall),
    (b"class C extends Base{['constructor'](){super();}}", InvalidSuperCall),
    (
      b"class C extends Base{constructor(){function f(){super();}}}",
      InvalidSuperCall,
    ),
    (b"class C{m(){function f(){return super.value;}}}", InvalidSuperProperty),
    (b"class C{m(){return super;}}", InvalidSuperExpression),
    (b"class C{m(){return ()=>super();}}", InvalidSuperCall),
    (b"class C{async m(a=await value){}}", AwaitInParameters),
    (b"class C{*m(a=yield value){}}", YieldInParameters),
    (b"class C{async *m(a=await value){}}", AwaitInParameters),
    (b"class C{async *m(a=yield value){}}", YieldInParameters),
    (b"class C{m(){yield value;}}", ExpectedExpression),
    (b"outer:while(x){class C{m(){break outer;}}}", InvalidJumpTarget),
    (b"while(x){class C{m(){continue;}}}", InvalidJumpTarget),
    (b"class C{[super.value](){return super.value;}}", InvalidSuperProperty),
    (b"class C{[new.invalid](){return new.target;}}", InvalidMetaProperty),
    (b"class C{async m=1;}", ExpectedToken),
    (b"class C{get x=1;}", ExpectedToken),
    (b"class C{*m=1;}", ExpectedToken),
    (b"class C{async get x(){}}", ExpectedToken),
    (b"class C{g\\u0065t x(){}}", ExpectedToken),
    (b"class C{a\\u0073ync m(){}}", ExpectedToken),
    (b"class C{st\\u0061tic m(){}}", ExpectedToken),
  ]
  let mut checks = 0
  for resource_management in [@parser.ResourceManagement::Disabled, Tc39V1] {
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      for tokens in [false, true] {
        for preserve_parens in [false, true] {
          for bytes in valid {
            let parsed = @parser.parse(
              input(bytes),
              lang=JavaScript,
              source_type~,
              resource_management~,
              tokens~,
              preserve_parens~,
            )
            assert_false(
              parsed.has_errors(),
              msg="valid \{Repr(bytes)}: \{Repr(parsed.diagnostics())}",
            )
            parsed.tree.validate()
            checks += 1
          }
          for (bytes, code) in invalid {
            let parsed = @parser.parse(
              input(bytes),
              lang=JavaScript,
              source_type~,
              resource_management~,
              tokens~,
              preserve_parens~,
            )
            assert_true(
              parsed.has_errors(),
              msg="invalid accepted \{Repr(bytes)}",
            )
            assert_true(
              parsed.diagnostics().any(diagnostic => diagnostic.code == code),
              msg="\{Repr(bytes)} expected \{Repr(code)}: \{Repr(parsed.diagnostics())}",
            )
            parsed.tree.validate()
            checks += 1
          }
        }
      }
    }
  }
  assert_eq(checks, (valid.length() + invalid.length()) * 24)
  println(
    "class-method-grammar valid=\{valid.length()} invalid=\{invalid.length()} policies=\{checks}",
  )
}
