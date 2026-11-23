///|
test "class fields and newly supported methods retain recovery and following anchors in all policies" {
  let sources : Array[(Bytes, Bool)] = [
    (b"class C{x=;y=2;}debugger;", true),
    (b"class C{x,y;z=2;}debugger;", true),
    (b"class C{x=1,y=2;z=3;}debugger;", true),
    (b"class C{[a,b]=1;z=2;}debugger;", true),
    (b"class C{constructor;z=2;}debugger;", true),
    (b"class C{static prototype=1;z=2;}debugger;", true),
    (b"class C{x=arguments;z=2;}debugger;", true),
    (b"class C{x=super();z=2;}debugger;", true),
    (b"class C{x=yield;z=2;}debugger;", true),
    (b"class C{x y\nz=2;}debugger;", true),
    (b"class C{x=()=>{break;};z=2;}debugger;", true),
    (b"class C{m(a={x:1}){return `${{v:1}.v}`;}z=2;}debugger;", false),
    (b"class C{static(){if(x){f();}}z=2;}debugger;", false),
    (b"class C{static{if(x){f();}}z=2;}debugger;", false),
    (b"class C{get x(){return y;}z=2;}debugger;", false),
    (b"class C{accessor x=1;z=2;}debugger;", true),
  ]
  let mut policies = 0
  let mut anchors = 0
  for (bytes, diagnosed) in sources {
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      policies += verify_expression_modes(bytes, source_type~)
      for tokens in [false, true] {
        for preserve_parens in [false, true] {
          let result = @parser.parse(
            input(bytes),
            lang=JavaScript,
            source_type~,
            tokens~,
            preserve_parens~,
          )
          assert_eq(result.has_errors(), diagnosed, msg="\{Repr(bytes)}")
          assert_false(result.diagnostics().any(d => d.code == InvalidAst))
          result.tree.validate()
          let root = result.tree.root()
          let anchor = result.tree.child_at(
            root,
            result.tree.child_count(root) - 1,
          )
          assert_eq(
            result.tree.kind(anchor),
            DebuggerStatement,
            msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
          )
          assert_eq(
            result.source().slice(result.tree.span(anchor)).unwrap(),
            b"debugger;",
          )
          let body = field_body(result)
          assert_eq((result.tree.flags(body) & @ast.RECOVERED) != 0U, diagnosed)
          assert_true(result.tree.child_count(body) >= 2, msg="\{Repr(bytes)}")
          let last_field = result.tree.child_at(
            body,
            result.tree.child_count(body) - 1,
          )
          guard result.tree.data(last_field)
            is PropertyDefinition(_, Some(value), false, false) else {
            fail("valid field anchor lost")
          }
          assert_eq(result.tree.kind(value), NumericLiteral)
          assert_eq(result.tree.flags(last_field), 0U)
          for diagnostic in result.diagnostics() {
            assert_true(result.source().slice(diagnostic.span) is Some(_))
          }
          anchors += 1
        }
      }
    }
  }
  assert_eq(policies, sources.length() * 24)
  assert_eq(anchors, sources.length() * 12)
  println(
    "class-field-recovery sources=\{sources.length()} policies=\{policies} anchors=\{anchors}",
  )
}

///|
test "missing field initializer has an exact zero-width Error child and explicit semicolon extent" {
  let result = @parser.parse(
    input(b"class C{x=;y=2;}debugger;"),
    lang=JavaScript,
  )
  let tree = result.tree
  tree.validate()
  let field = tree.child_at(field_body(result), 0)
  guard tree.data(field) is PropertyDefinition(key, Some(value), false, false) else {
    fail("missing initializer shape lost")
  }
  assert_eq(tree.raw_text(key), b"x")
  assert_eq(tree.kind(value), ErrorNode)
  assert_eq(tree.span(value), { start: 10, end: 10, })
  assert_eq(tree.span(field), { start: 8, end: 11, })
  assert_eq(tree.flags(field), @ast.RECOVERED)
  assert_eq(result.diagnostics().length(), 1)
  assert_eq(result.diagnostics()[0].code, ExpectedExpression)
  assert_eq(result.diagnostics()[0].span, { start: 10, end: 11, })
}

///|
test "field native budgets publish owning empty trees without changing retained snapshots" {
  let original = input(b"class Old{static #x=1;[key]=()=>super.value;}")
  let old = @parser.parse(original, lang=JavaScript, tokens=true)
  assert_false(old.has_errors())
  let old_field = old.tree.child_at(field_body(old), 0)
  let old_data = old.tree.data(old_field)
  let saved_tokens = old.tokens().to_owned()
  let nested = StringBuilder()
  nested.write_string("const C=")
  for _ in 0..<128 {
    nested.write_string("class{x=")
  }
  nested.write_string("class{x=1;}")
  for _ in 0..<128 {
    nested.write_string(";}")
  }
  nested.write_string(";")
  let deep = @utf8.encode(nested.to_string())
  let mut checks = 0
  for
    (bytes, max_nodes, max_work, max_depth, code) in [
      (b"class C{x=1;}", 2, 10000, 64, @diagnostics.Code::NodeBudgetExceeded),
      (b"class C{x=()=>({a:1,b:2});}", 1000, 40, 64, WorkBudgetExceeded),
      (deep, 10000, 1000000, 16, WorkBudgetExceeded),
      (deep, 10000, 1000000, 256, WorkBudgetExceeded),
    ] {
    for tokens in [false, true] {
      for preserve_parens in [false, true] {
        let source = original.revise(bytes).unwrap()
        let result = @parser.parse(
          source,
          lang=JavaScript,
          max_nodes~,
          max_work~,
          max_depth~,
          tokens~,
          preserve_parens~,
        )
        assert_true(
          result.diagnostics().any(d => d.code == code),
          msg="\{Repr(result.diagnostics())}",
        )
        assert_eq(result.tree.node_count(), 1)
        assert_eq(result.tree.child_count(result.tree.root()), 0)
        assert_eq(result.source().bytes(), bytes[:])
        assert_eq(result.source().generation(), source.generation())
        result.tree.validate()
        assert_eq(old.tree.data(old_field), old_data)
        assert_eq(old.tokens(), saved_tokens[:])
        assert_eq(old.source().bytes(), original.bytes())
        old.tree.validate()
        checks += 1
      }
    }
  }
  assert_eq(checks, 16)
  println("class-field-budgets owning-checks=16 nested-initializers=128")
}
