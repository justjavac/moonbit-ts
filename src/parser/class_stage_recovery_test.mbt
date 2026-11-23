///|
test "combined class errors in NoIn heads preserve member loop and outer statement anchors" {
  let cases : Array[(String, @diagnostics.Code)] = [
    ("#x;#x;", DuplicatePrivateName),
    ("get #x(){}static set #x(v){}", DuplicatePrivateName),
    ("constructor(){}constructor(){}", DuplicateConstructor),
    ("async constructor(){}", InvalidConstructor),
    ("*constructor(){}", InvalidConstructor),
    ("get constructor(){}", InvalidConstructor),
    ("static prototype(){}", InvalidClassMethod),
    ("#constructor;", InvalidClassField),
    ("get x(v){}", InvalidAccessorParameters),
    ("set x(...v){}", InvalidAccessorParameters),
    ("async m(a=await value){}", AwaitInParameters),
    ("*m(a=yield value){}", YieldInParameters),
    ("m(){return super();}", InvalidSuperCall),
    ("m(){function nested(){return super.value;}}", InvalidSuperProperty),
    ("x=arguments;", InvalidFieldArguments),
    ("x=()=>arguments;", InvalidFieldArguments),
    ("x=yield;", ExpectedExpression),
    ("static{return;}", InvalidStaticReturn),
    ("static{await value;}", InvalidStaticAwait),
    ("static{arguments;}", InvalidStaticArguments),
    ("static{for await(const x of xs){}}", InvalidStaticAwait),
    ("static{break;}", InvalidJumpTarget),
    ("static{with(x){}}", StrictWith),
    ("m(a=1){'use strict';}", StrictNonSimpleParameters),
  ]
  let mut policies = 0
  let mut anchors = 0
  for (item, code) in cases {
    let bytes = @utf8.encode(
      "for(let C=class extends Base{\{item}tail=2;n(){return 3;}};;){break;}debugger;",
    )
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      for resource_management in [@parser.ResourceManagement::Disabled, Tc39V1] {
        for preserve_parens in [false, true] {
          for tokens in [false, true] {
            for comments in [false, true] {
              let result = @parser.parse(
                input(bytes),
                lang=JavaScript,
                source_type~,
                resource_management~,
                preserve_parens~,
                tokens~,
                comments=if comments { Collect } else { Skip },
              )
              result.tree.validate()
              assert_true(
                result.diagnostics().any(d => d.code == code),
                msg="\{item} \{Repr(result.diagnostics())}",
              )
              assert_false(
                result
                .diagnostics()
                .any(d => {
                  d.code
                  is (InvalidAst | WorkBudgetExceeded | NodeBudgetExceeded)
                }),
              )
              for diagnostic in result.diagnostics() {
                assert_true(result.source().slice(diagnostic.span) is Some(_))
              }
              let tree = result.tree
              let root = tree.root()
              assert_eq(tree.child_count(root), 2)
              let iteration = tree.child_at(root, 0)
              let outside = tree.child_at(root, 1)
              guard tree.data(iteration)
                is ForStatement(Some(_), None, None, loop_body) else {
                fail("complete enclosing for head lost")
              }
              assert_eq(tree.kind(outside), DebuggerStatement)
              assert_eq(
                result.source().slice(tree.span(outside)).unwrap(),
                b"debugger;",
              )
              let jump = tree.child_at(loop_body, 0)
              assert_eq(tree.kind(jump), BreakStatement)
              assert_eq(tree.flags(jump), 0U)
              let mut found = 0
              for index in 0..<tree.node_count() {
                let id = @ast.NodeId::from_index(index).unwrap()
                if tree.data(id) is ClassExpression(None, Some(_), body) &&
                  tree.span(id).start == 10 {
                  let count = tree.child_count(body)
                  assert_true(count >= 3)
                  let field = tree.child_at(body, count - 2)
                  let function = tree.child_at(body, count - 1)
                  assert_eq(tree.kind(field), PropertyDefinition)
                  assert_eq(tree.kind(function), MethodDefinition)
                  assert_eq(
                    result.source().slice(tree.span(field)).unwrap(),
                    b"tail=2;",
                  )
                  assert_eq(
                    result.source().slice(tree.span(function)).unwrap(),
                    b"n(){return 3;}",
                  )
                  assert_eq(tree.flags(field), 0U)
                  assert_eq(tree.flags(function), 0U)
                  assert_eq(tree.flags(body) & @ast.RECOVERED, @ast.RECOVERED)
                  found += 1
                }
              }
              assert_eq(found, 1)
              anchors += 4
              policies += 1
            }
          }
        }
      }
    }
  }
  assert_eq(policies, 1152)
  assert_eq(anchors, 4608)
  println(
    "class-stage-recovery sources=24 policies=\{policies} anchors=\{anchors}",
  )
}

///|
test "combined class work depth and node limits preserve owning older native snapshots" {
  let original = input(
    b"class Old{#x;#y;static{this.x=1;}async m(){return await value;}}",
  )
  let old = @parser.parse(original, lang=JavaScript, tokens=true)
  assert_false(old.has_errors())
  let old_body = field_body(old)
  let old_data = old.tree.data(old_body)
  let old_tokens = old.tokens().to_owned()
  let changed = original
    .revise(
      b"for(let C=class extends Base{#x;#y;constructor(a=()=>super.x){super(a());}static{this.y=new.target;}async m(){return await value;}};;){break;}",
    )
    .unwrap()
  let mut checks = 0
  for
    (max_nodes, max_work, max_depth, code) in [
      (2, 100000, 128, @diagnostics.Code::NodeBudgetExceeded),
      (10000, 40, 128, WorkBudgetExceeded),
      (10000, 100000, 2, WorkBudgetExceeded),
    ] {
    for source_type in [@parser.SourceType::Script, Module, CommonJs] {
      for preserve_parens in [false, true] {
        for tokens in [false, true] {
          let result = @parser.parse(
            changed,
            lang=JavaScript,
            source_type~,
            preserve_parens~,
            tokens~,
            max_nodes~,
            max_work~,
            max_depth~,
          )
          assert_true(result.diagnostics().any(d => d.code == code))
          result.tree.validate()
          assert_eq(result.tree.node_count(), 1)
          assert_eq(result.source().generation(), changed.generation())
          assert_eq(old.tree.data(old_body), old_data)
          assert_eq(old.tokens(), old_tokens[:])
          old.tree.validate()
          checks += 1
        }
      }
    }
  }
  assert_eq(checks, 36)
  println("class-stage-budgets owning-checks=\{checks}")
}
