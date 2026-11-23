///|
test "static and private recovery retain following fields methods and outer debugger in every policy" {
  let sources = [
    "static{arguments;}", "static{return;}", "static{await value;}", "static{super();}",
    "static{break;}", "static{with(value){}}", "static{const x=;}", "static{this.x=;}",
    "static{throw\nvalue;}", "static{const q=`${}`;}", "static{for await(const x of xs){}}",
    "#x;#x;", "#x;#x(){}", "get #x(){}get #x(){}", "static get #x(){}set #x(v){}",
    "#x;#\\u0078;",
  ]
  let mut policies = 0
  let mut anchors = 0
  for item in sources {
    let bytes = @utf8.encode("class C{\{item}z=2;m(){return 1;}}debugger;")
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
          assert_true(parsed.has_errors(), msg=item)
          assert_false(
            parsed
            .diagnostics()
            .any(d => {
              d.code is (InvalidAst | WorkBudgetExceeded | NodeBudgetExceeded)
            }),
          )
          parsed.tree.validate()
          let body = field_body(parsed)
          let count = parsed.tree.child_count(body)
          assert_true(count >= 3, msg="\{item} \{Repr(parsed.diagnostics())}")
          let field = parsed.tree.child_at(body, count - 2)
          let function = parsed.tree.child_at(body, count - 1)
          let root = parsed.tree.root()
          let debugger = parsed.tree.child_at(
            root,
            parsed.tree.child_count(root) - 1,
          )
          assert_eq(parsed.tree.kind(field), PropertyDefinition)
          assert_eq(parsed.tree.kind(function), MethodDefinition)
          assert_eq(parsed.tree.kind(debugger), DebuggerStatement)
          assert_eq(
            parsed.source().slice(parsed.tree.span(field)).unwrap(),
            b"z=2;",
          )
          assert_eq(
            parsed.source().slice(parsed.tree.span(function)).unwrap(),
            b"m(){return 1;}",
          )
          assert_eq(
            parsed.source().slice(parsed.tree.span(debugger)).unwrap(),
            b"debugger;",
          )
          assert_eq(parsed.tree.flags(field), 0U)
          assert_eq(parsed.tree.flags(function), 0U)
          assert_true((parsed.tree.flags(body) & @ast.RECOVERED) != 0U)
          anchors += 3
        }
      }
    }
  }
  println(
    "class-static-recovery sources=\{sources.length()} policies=\{policies} anchors=\{anchors}",
  )
}

///|
test "static native budgets retain owning old trees and bound deep nested class blocks" {
  let original = input(
    b"class Old{#x;#y;static{this.x=1;}m(){return arguments;}}",
  )
  let old = @parser.parse(original, lang=JavaScript, tokens=true)
  assert_false(old.has_errors())
  let body = field_body(old)
  let old_data = old.tree.data(body)
  let old_tokens = old.tokens().to_owned()
  let nested = StringBuilder()
  for _ in 0..<128 {
    nested.write_string("class C{static{")
  }
  nested.write_string("this.x=1;")
  for _ in 0..<128 {
    nested.write_string("}}")
  }
  let deep = @utf8.encode(nested.to_string())
  let mut checks = 0
  for
    (bytes, max_nodes, max_work, max_depth, code) in [
      (
        b"class C{static{this.x=1;}}",
        2,
        10000,
        64,
        @diagnostics.Code::NodeBudgetExceeded,
      ),
      (
        b"class C{#x;#y;static{this.x=()=>super.value;}}",
        1000,
        40,
        64,
        WorkBudgetExceeded,
      ),
      (deep, 10000, 1000000, 16, WorkBudgetExceeded),
      (deep, 10000, 1000000, 128, WorkBudgetExceeded),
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
        result.tree.validate()
        assert_eq(result.tree.node_count(), 1)
        assert_eq(result.tree.child_count(result.tree.root()), 0)
        assert_eq(result.source().bytes(), bytes[:])
        assert_eq(result.source().generation(), source.generation())
        assert_eq(old.tree.data(body), old_data)
        assert_eq(old.tokens(), old_tokens[:])
        old.tree.validate()
        checks += 1
      }
    }
  }
  println("class-static-budgets owning-checks=\{checks} nested-blocks=128")
}
