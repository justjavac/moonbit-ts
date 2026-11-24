///|
test "missing import clauses and malformed attributes preserve exact following declaration anchors" {
  let prefixes = [
    "import ;", "import * as ;", "import * as\n", "import d,broken\n", "import {a as} from 'm';",
    "import {a, from 'm';", "import {a as b\n", "import 'm' with\n", "import 'm' with {\n",
    "import 'm' with {type:\n", "import 'm' with {type:1};", "import 'm' with {type:'x'\n",
    "import 'm' with {type:true,mode:'json'};", "import d from\n", "import {a as\n",
    "import 'm' with {type:'json',mode:};",
  ]
  let mut policies = 0
  let mut anchors = 0
  for prefix in prefixes {
    let text = prefix + "\nlet anchor=1;debugger;"
    for source_type in [@parser.SourceType::Module, Script, CommonJs] {
      for preserve_parens in [false, true] {
        for tokens in [false, true] {
          for comments in [false, true] {
            let result = @parser.parse(
              input(@utf8.encode(text)),
              lang=JavaScript,
              source_type~,
              preserve_parens~,
              tokens~,
              comments=if comments { Collect } else { Skip },
            )
            errdefer println(
              "import recovery source=\{text} goal=\{Repr(source_type)}",
            )
            assert_true(result.has_errors())
            assert_false(
              result
              .diagnostics()
              .iter()
              .any(d => {
                d.code is (InvalidAst | NodeBudgetExceeded | WorkBudgetExceeded)
              }),
            )
            let tree = result.tree
            tree.validate()
            let count = tree.child_count(tree.root())
            assert_true(count >= 3)
            let declaration = tree.child_at(tree.root(), count - 2)
            guard tree.data(declaration) is VariableStatement(Let, entries) else {
              fail("let anchor was consumed by import recovery")
            }
            guard tree.data(tree.list_at(entries, 0))
              is VariableDeclarator(binding, Some(value)) else {
              fail("anchor fields changed")
            }
            assert_eq(tree.raw_text(binding), b"anchor")
            assert_eq(tree.raw_text(value), b"1")
            assert_eq(
              tree.source().slice(tree.span(declaration)).unwrap(),
              b"let anchor=1;",
            )
            let last = tree.child_at(tree.root(), count - 1)
            assert_eq(tree.kind(last), DebuggerStatement)
            assert_eq(
              tree.source().slice(tree.span(last)).unwrap(),
              b"debugger;",
            )
            assert_eq(tree.flags(declaration), 0U)
            assert_eq(tree.flags(last), 0U)
            anchors += 2
            policies += 1
          }
        }
      }
    }
  }
  assert_eq(policies, 384)
  assert_eq(anchors, 768)
  println("static-import-recovery sources=16 policies=384 anchors=768")
}

///|
test "missing alias and attribute values retain zero-width Error children without replacing valid fields" {
  for text in ["import {a as} from 'm';", "import 'm' with {type:};"] {
    let result = @parser.parse(input(@utf8.encode(text)), lang=JavaScript)
    let tree = result.tree
    tree.validate()
    let import_node = tree.child_at(tree.root(), 0)
    assert_eq(tree.flags(import_node), @ast.RECOVERED)
    guard tree.data(import_node)
      is ImportDeclaration(specifiers, module_source, attributes) else {
      fail("missing recovered import")
    }
    assert_eq(tree.kind(module_source), StringLiteral)
    let error = if attributes is Present(entries) {
      guard tree.data(tree.list_at(entries, 0)) is ImportAttribute(key, value) else {
        fail("missing recovered attribute")
      }
      assert_eq(tree.identifier_role(key), Name)
      value
    } else {
      guard tree.data(tree.list_at(specifiers, 0))
        is ImportSpecifier(name, binding) else {
        fail("missing recovered alias")
      }
      assert_eq(tree.identifier_role(name), Name)
      binding
    }
    assert_eq(tree.kind(error), ErrorNode)
    let span = tree.span(error)
    assert_eq(span.start, span.end)
    assert_eq(tree.span(import_node), {
      start: 0,
      end: @utf8.encode(text).length(),
    })
  }
  println("static-import-recovery exact-empty-children=2")
}

///|
test "static import work node and depth budgets retain old owning results and root metadata" {
  let source = input(b"import d,{a as b} from 'm' with {type:'json'};")
  let old = @parser.parse(source, lang=JavaScript, tokens=true)
  assert_false(old.has_errors())
  let old_data = old.tree.data(old.tree.child_at(old.tree.root(), 0))
  let old_tokens = old.tokens().to_owned()
  let many = StringBuilder()
  many.write_string("import 'm' with {")
  for index in 0..<1024 {
    if index > 0 {
      many.write_string(",")
    }
    many.write_string("key\{index}:'value'")
  }
  many.write_string("};")
  let many = @utf8.encode(many.to_string())
  let mut checks = 0
  for
    (bytes, max_nodes, max_work, max_depth, code) in [
      (
        source.bytes().to_owned(),
        2,
        10000,
        32,
        @diagnostics.Code::NodeBudgetExceeded,
      ),
      (source.bytes().to_owned(), 1000, source.length(), 32, WorkBudgetExceeded),
      (source.bytes().to_owned(), 1000, 10000, 0, WorkBudgetExceeded),
      (many, 10000, many.length() + 1000, 32, WorkBudgetExceeded),
    ] {
    for source_type in [@parser.SourceType::Module, Script, CommonJs] {
      for tokens in [false, true] {
        let revision = source.revise(bytes).unwrap()
        let result = @parser.parse(
          revision,
          lang=JavaScript,
          source_type~,
          tokens~,
          max_nodes~,
          max_work~,
          max_depth~,
        )
        assert_true(result.diagnostics().iter().any(d => d.code == code))
        result.tree.validate()
        assert_eq(result.tree.node_count(), 1)
        assert_eq(result.tree.child_count(result.tree.root()), 0)
        assert_eq(result.tree.source_type(), source_type)
        assert_eq(result.source().generation(), revision.generation())
        assert_eq(
          old.tree.data(old.tree.child_at(old.tree.root(), 0)),
          old_data,
        )
        assert_eq(old.tokens(), old_tokens[:])
        checks += 1
      }
    }
  }
  assert_eq(checks, 24)
  println("static-import-budgets owning-checks=24")
}
