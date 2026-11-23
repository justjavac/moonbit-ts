///|
test "class method errors preserve following valid field method and outer statement anchors" {
  let sources : Array[Bytes] = [
    b"class C{m()x=1;z=2;n(){return 3;}}debugger;", b"class C{m(a=1 {return a;}z=2;n(){return 3;}}debugger;",
    b"class C{m(a)){}z=2;n(){return 3;}}debugger;", b"class C{m(a,a){return a;}z=2;n(){return 3;}}debugger;",
    b"class C{get x(a){return a;}z=2;n(){return 3;}}debugger;", b"class C{set x(...a){}z=2;n(){return 3;}}debugger;",
    b"class C{async m=1;z=2;n(){return 3;}}debugger;", b"class C{*m=1;z=2;n(){return 3;}}debugger;",
    b"class C{get x=1;z=2;n(){return 3;}}debugger;", b"class C{async m(a=await x){return a;}z=2;n(){return 3;}}debugger;",
    b"class C{m(){function f(){return super.value;}}z=2;n(){return 3;}}debugger;",
    b"class C extends B{constructor(){super();}constructor(){super();}z=2;n(){return 3;}}debugger;",
    b"class C{static prototype(){return 1;}z=2;n(){return 3;}}debugger;", b"class C{#constructor(){return 1;}z=2;n(){return 3;}}debugger;",
    b"class C{async m=/{}/;z=2;n(){return 3;}}debugger;", b"class C{get x=`a${{v:1}.v}b`;z=2;n(){return 3;}}debugger;",
  ]
  let mut policies = 0
  let mut anchors = 0
  for bytes in sources {
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      policies += verify_expression_modes(bytes, source_type~)
      for tokens in [false, true] {
        for preserve_parens in [false, true] {
          let parsed = @parser.parse(
            input(bytes),
            lang=JavaScript,
            source_type~,
            tokens~,
            preserve_parens~,
          )
          assert_true(parsed.has_errors(), msg="\{Repr(bytes)}")
          assert_false(parsed.diagnostics().any(d => d.code == InvalidAst))
          parsed.tree.validate()
          let tree = parsed.tree
          let root = tree.root()
          let outside = tree.child_at(root, tree.child_count(root) - 1)
          assert_eq(
            tree.kind(outside),
            DebuggerStatement,
            msg="\{Repr(bytes)} \{Repr(parsed.diagnostics())}",
          )
          assert_eq(
            parsed.source().slice(tree.span(outside)).unwrap(),
            b"debugger;",
          )
          let body = field_body(parsed)
          assert_true((tree.flags(body) & @ast.RECOVERED) != 0U)
          let count = tree.child_count(body)
          assert_true(
            count >= 3,
            msg="\{Repr(bytes)} \{Repr(parsed.diagnostics())}",
          )
          let method_anchor = tree.child_at(body, count - 1)
          guard tree.data(method_anchor)
            is MethodDefinition(key, _, Method, false, false) else {
            fail("valid method anchor lost")
          }
          assert_eq(tree.raw_text(key), b"n")
          assert_eq(tree.flags(method_anchor), 0U)
          assert_eq(
            parsed.source().slice(tree.span(method_anchor)).unwrap(),
            b"n(){return 3;}",
          )
          let field_anchor = tree.child_at(body, count - 2)
          guard tree.data(field_anchor)
            is PropertyDefinition(key, Some(value), false, false) else {
            fail("valid field anchor lost")
          }
          assert_eq(tree.raw_text(key), b"z")
          assert_eq(tree.kind(value), NumericLiteral)
          assert_eq(tree.flags(field_anchor), 0U)
          for diagnostic in parsed.diagnostics() {
            assert_true(parsed.source().slice(diagnostic.span) is Some(_))
          }
          anchors += 3
        }
      }
    }
  }
  assert_eq(policies, 384)
  assert_eq(anchors, 576)
  println("class-method-recovery sources=16 policies=384 anchors=576")
}

///|
test "malformed method prefixes retain exact source ranges through regexp and templates" {
  for
    text in [
      "async m=1;", "*m=1;", "get x=1;", "async m=/{}/;", "get x=`a${{v:1}.v}b`;",
    ] {
    let parsed = @parser.parse(
      input(@utf8.encode("class C{\{text}z=2;n(){}}debugger;")),
      lang=JavaScript,
    )
    assert_true(parsed.has_errors())
    parsed.tree.validate()
    let body = field_body(parsed)
    assert_eq(parsed.tree.child_count(body), 3, msg=text)
    let recovered = parsed.tree.child_at(body, 0)
    assert_eq(parsed.tree.kind(recovered), ErrorNode)
    assert_eq(
      parsed.source().slice(parsed.tree.span(recovered)).unwrap(),
      @utf8.encode(text)[:],
    )
  }
}

///|
test "method budgets publish owning empty trees while retained method snapshots remain unchanged" {
  let original = input(
    b"class Old{constructor(x){this.x=x;}m(){return super.value;}}",
  )
  let old = @parser.parse(original, lang=JavaScript, tokens=true)
  assert_false(old.has_errors())
  let saved = old.tree.child_at(field_body(old), 1)
  let data = old.tree.data(saved)
  let tokens_before = old.tokens().to_owned()
  let nested = StringBuilder()
  nested.write_string("const C=")
  for _ in 0..<128 {
    nested.write_string("class{m(){return ")
  }
  nested.write_string("0;")
  for _ in 0..<128 {
    nested.write_string("}};")
  }
  let deep = @utf8.encode(nested.to_string())
  let mut checks = 0
  for
    (bytes, max_nodes, max_work, max_depth, code) in [
      (
        b"class C{m(){return 1;}}",
        2,
        10000,
        64,
        @diagnostics.Code::NodeBudgetExceeded,
      ),
      (b"class C{m(a=()=>({x:1})){return a;}}", 1000, 8, 64, WorkBudgetExceeded),
      (deep, 10000, 1000000, 16, WorkBudgetExceeded),
      (deep, 10000, 1000000, 256, WorkBudgetExceeded),
    ] {
    for tokens in [false, true] {
      for preserve_parens in [false, true] {
        let source = original.revise(bytes).unwrap()
        let parsed = @parser.parse(
          source,
          lang=JavaScript,
          max_nodes~,
          max_work~,
          max_depth~,
          tokens~,
          preserve_parens~,
        )
        assert_true(
          parsed.diagnostics().any(d => d.code == code),
          msg="\{Repr(parsed.diagnostics())}",
        )
        assert_eq(parsed.tree.node_count(), 1)
        assert_eq(parsed.tree.child_count(parsed.tree.root()), 0)
        assert_eq(parsed.source().bytes(), bytes[:])
        assert_eq(parsed.source().generation(), source.generation())
        parsed.tree.validate()
        assert_eq(old.tree.data(saved), data)
        assert_eq(old.tokens(), tokens_before[:])
        assert_eq(old.source().bytes(), original.bytes())
        old.tree.validate()
        checks += 1
      }
    }
  }
  assert_eq(checks, 16)
  println("class-method-budgets owning-checks=16 nested-methods=128")
}
