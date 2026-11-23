///|
test "static blocks keep exact UTF8 spans and direct statement lists without Block wrappers" {
  let bytes = @utf8.encode("class C{static{值;}static{}}")
  assert_eq(bytes.length(), 29)
  let result = @parser.parse(input(bytes), lang=JavaScript, tokens=true)
  assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
  let tree = result.tree
  tree.validate()
  assert_eq(tree.node_count(), 8)
  assert_eq(tree.extras_count(), 4)
  let ids = Array::makei(8, index => @ast.NodeId::from_index(index).unwrap())
  for
    (index, start, end) in [
      (0, 6, 7),
      (1, 15, 18),
      (2, 15, 19),
      (3, 8, 20),
      (4, 20, 28),
      (5, 7, 29),
      (6, 0, 29),
      (7, 0, 29),
    ] {
    assert_eq(tree.span(ids[index]), { start, end, })
  }
  guard tree.data(ids[3]) is StaticBlock(first) else {
    fail("missing static block")
  }
  guard tree.data(ids[4]) is StaticBlock(second) else {
    fail("missing empty static block")
  }
  assert_eq(first.length(), 1)
  assert_eq(second.length(), 0)
  assert_eq(tree.child_at(ids[3], 0), ids[2])
  assert_eq(tree.child_count(ids[4]), 0)
  assert_eq(tree.child_at(ids[5], 0), ids[3])
  assert_eq(tree.child_at(ids[5], 1), ids[4])
  assert_eq(tree.identifier_role(ids[0]), Binding)
  assert_eq(tree.identifier_role(ids[1]), Reference)
  assert_eq(tree.raw_text(ids[1]), @utf8.encode("值")[:])
  assert_eq(tree.flags(ids[3]), 0U)
  assert_eq(tree.flags(ids[4]), 0U)
}

///|
test "static block grammar restores ordinary nested functions and isolates control permissions" {
  let valid = [
    "class C{static{}}", "class C{static{x();}static{y();}}", "class C{static\n{this.x=1;}static(){return 1;}static=2;}",
    "class C{x=1;static{this.x=2;}m(){return this.x;}}", "class C extends B{static{super.value;new.target;()=>super.value;()=>new.target;}}",
    "class C{static{const f=()=>{return 1;};const g=async()=>await value;}}", "class C{static{function f(){return arguments;}const g=function*(){yield value;};}}",
    "class C{static{const o={m(){return arguments;},async n(){return await value;}};}}",
    "class C{static{while(x){break;}outer:for(;;){continue outer;}}}", "class C{static{switch(x){case 1:break;default:break;}}}",
    "class C{static{try{throw x;}catch(e){this.e=e;}finally{cleanup();}}}", "class C{static{class D{static{this.x=1;}m(){return arguments;}}}}",
    "class C{static #x=1;static{this.#x=2;}static #m(){return this.#x;}}", "class C{get #x(){return 1;}set #x(v){}static{}}",
    "class C{static get #x(){return 1;}static set #x(v){}static{}}", "class C{#x=class{#x=1;};static{const D=class{#x=2;};}}",
    "class C{static{\"use strict\";this.x=1;}}", "class C{static{this.await;({await:1});this.yield;({arguments:1});}}",
    "async function f(){class C{static{this.x=1;}}return await value;}", "function* f(){class C{static{this.x=1;}}yield value;}",
    "function f(a=class{static{this.x=new.target;}}){return a;}", "class C{static{var x;}static{var x;}}",
    "class C{static{let x;}static{let x;}}", "class C{static{const \u503c=1;this.x=\u503c;}}",
  ]
  let invalid : Array[(String, @diagnostics.Code)] = [
    ("class C{static{return;}}", InvalidStaticReturn),
    ("class C{static{()=>{return 1;};return;}}", InvalidStaticReturn),
    ("class C{static{super();}}", InvalidSuperCall),
    ("class C{static{()=>super();}}", InvalidSuperCall),
    ("class C{static{arguments;}}", InvalidStaticArguments),
    ("class C{static{()=>arguments;}}", InvalidStaticArguments),
    ("class C{static{async()=>arguments;}}", InvalidStaticArguments),
    ("class C{static{({arguments});}}", InvalidStaticArguments),
    ("class C{static{({arguments=1}=value);}}", InvalidStaticArguments),
    ("class C{static{arg\\u0075ments;}}", InvalidStaticArguments),
    ("class C{static{const D=class{[arguments]=1;};}}", InvalidStaticArguments),
    ("class C{static{await value;}}", InvalidStaticAwait),
    ("class C{static{await;}}", InvalidStaticAwait),
    ("class C{static{for await(const x of values){}}}", InvalidStaticAwait),
    ("class C{static{let await;}}", InvalidBindingIdentifier),
    ("class C{static{var await;}}", InvalidBindingIdentifier),
    ("class C{static{let \\u0061wait;}}", InvalidBindingIdentifier),
    ("class C{static{(await)=>1;}}", InvalidBindingIdentifier),
    ("class C{static{let yield;}}", InvalidBindingIdentifier),
    ("class C{static{yield value;}}", ExpectedExpression),
    ("while(x){class C{static{break;}}}", InvalidJumpTarget),
    ("outer:while(x){class C{static{continue outer;}}}", InvalidJumpTarget),
    ("switch(x){default:class C{static{break;}}}", InvalidJumpTarget),
    ("class C{static{with(value){}}}", StrictWith),
    ("class C{static{eval=1;}}", InvalidAssignmentTarget),
    ("class C{static{let arguments;}}", InvalidBindingIdentifier),
    ("class C{static{this.x=010;}}", InvalidNumber),
    ("class C{static{this.x='\\1';}}", InvalidStringEscape),
    ("class C{st\\u0061tic{}}", ExpectedToken),
  ]
  let mut policies = 0
  for source_type in [@parser.SourceType::Module, Script, CommonJs] {
    for tokens in [false, true] {
      for preserve_parens in [false, true] {
        for source in valid {
          let result = @parser.parse(
            input(@utf8.encode(source)),
            lang=JavaScript,
            source_type~,
            tokens~,
            preserve_parens~,
          )
          assert_false(
            result.has_errors(),
            msg="\{source}: \{Repr(result.diagnostics())}",
          )
          result.tree.validate()
          policies += 1
        }
        for (source, code) in invalid {
          let result = @parser.parse(
            input(@utf8.encode(source)),
            lang=JavaScript,
            source_type~,
            tokens~,
            preserve_parens~,
          )
          assert_true(result.has_errors(), msg=source)
          assert_true(
            result.diagnostics().any(d => d.code == code),
            msg="\{source}: \{Repr(result.diagnostics())}",
          )
          result.tree.validate()
          assert_false(
            result
            .diagnostics()
            .any(d => {
              d.code is (InvalidAst | WorkBudgetExceeded | NodeBudgetExceeded)
            }),
          )
          policies += 1
        }
      }
    }
  }
  println(
    "class-static-grammar valid=\{valid.length()} invalid=\{invalid.length()} policies=\{policies}",
  )
}

///|
test "private declaration rules compare canonical Unicode and allow only matching static getter setter pairs" {
  let names = [
    ("#x", "#x", true),
    ("#x", "#\\u0078", true),
    ("#私", "#\\u79c1", true),
    ("#\\u{79c1}", "#私", true),
    ("#x", "#y", false),
    ("#私", "#知", false),
  ]
  let forms = [
    ("", ";", 1),
    ("", "(){}", 1),
    ("get ", "(){}", 2),
    ("set ", "(value){}", 4),
  ]
  let mut policies = 0
  for (left, right, same) in names {
    for (before_a, after_a, kind_a) in forms {
      for (before_b, after_b, kind_b) in forms {
        for static_a in [false, true] {
          for static_b in [false, true] {
            let a = if static_a { "static " } else { "" }
            let b = if static_b { "static " } else { "" }
            let source = "class C{\{a}\{before_a}\{left}\{after_a}static{const D=class{#x;};}\{b}\{before_b}\{right}\{after_b}}"
            let duplicate = same &&
              !(static_a == static_b &&
              ((kind_a == 2 && kind_b == 4) || (kind_a == 4 && kind_b == 2)))
            for source_type in [@parser.SourceType::Module, Script, CommonJs] {
              for tokens in [false, true] {
                for preserve_parens in [false, true] {
                  let parsed = @parser.parse(
                    input(@utf8.encode(source)),
                    lang=JavaScript,
                    source_type~,
                    tokens~,
                    preserve_parens~,
                  )
                  assert_eq(
                    parsed.has_errors(),
                    duplicate,
                    msg="\{source}: \{Repr(parsed.diagnostics())}",
                  )
                  parsed.tree.validate()
                  let errors = parsed
                    .diagnostics()
                    .filter(d => d.code == DuplicatePrivateName)
                  assert_eq(errors.length(), if duplicate { 1 } else { 0 })
                  if duplicate {
                    assert_eq(parsed.diagnostics().length(), 1)
                    let body = field_body(parsed)
                    assert_true(
                      (parsed.tree.flags(body) & @ast.RECOVERED) != 0U,
                    )
                    assert_true(
                      (
                        parsed.tree.flags(parsed.tree.child_at(body, 2)) &
                        @ast.RECOVERED
                      ) !=
                      0U,
                    )
                  }
                  policies += 1
                }
              }
            }
          }
        }
      }
    }
  }
  println(
    "class-private-declarations canonical-pairs=\{names.length()} policies=\{policies}",
  )
}

///|
test "static strings stay ordinary statements and resource declarations require an explicit profile" {
  let bytes = b"class C{static{\"use strict\";\"ordinary\";}}"
  let result = @parser.parse(input(bytes), lang=JavaScript)
  assert_false(result.has_errors())
  let block = result.tree.child_at(field_body(result), 0)
  assert_eq(result.tree.kind(block), StaticBlock)
  for index in 0..<result.tree.child_count(block) {
    assert_eq(
      result.tree.flags(result.tree.child_at(block, index)) &
      (@ast.DIRECTIVE | @ast.USE_STRICT_DIRECTIVE),
      0U,
    )
  }
  for source_type in [@parser.SourceType::Module, Script, CommonJs] {
    let source = input(b"class C{static{using resource=getResource();}}")
    assert_true(
      @parser.parse(source, lang=JavaScript, source_type~).has_errors(),
    )
    let resource = @parser.parse(
      source,
      lang=JavaScript,
      source_type~,
      resource_management=Tc39V1,
    )
    assert_false(resource.has_errors(), msg="\{Repr(resource.diagnostics())}")
    resource.tree.validate()
    let suspended = @parser.parse(
      input(b"class C{static{await using resource=getResource();}}"),
      lang=JavaScript,
      source_type~,
      resource_management=Tc39V1,
    )
    assert_true(suspended.diagnostics().any(d => d.code == InvalidStaticAwait))
  }
}
