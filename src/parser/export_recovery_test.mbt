///|
test "malformed exports retain following exact let and debugger anchors under every source goal" {
  let prefixes = [
    "export ;", "export * from\n", "export * as\n", "export * from 'm' with\n", "export * from 'm' with {\n",
    "export {a, from 'm';", "export {a as\n", "export {\n", "export {a}\nfrom\n",
    "export {a} from 'm' with {type:\n", "export {} from 'm' with {type:1};", "export {} from 'm' with {type:'json',mode:};",
    "export {} with {type:'json'};", "export default\n", "export function f()\n",
    "export class C\n",
  ]
  let mut policies = 0
  let mut anchors = 0
  for prefix in prefixes {
    let text = prefix + "\nlet anchor=1;debugger;"
    for source_type in [@parser.SourceType::Module, Script, CommonJs] {
      for tokens in [false, true] {
        for comments in [false, true] {
          for preserve_parens in [false, true] {
            let result = @parser.parse(
              export_test_source(text),
              lang=JavaScript,
              source_type~,
              tokens~,
              preserve_parens~,
              comments=if comments { Collect } else { Skip },
            )
            errdefer println(
              "export recovery goal=\{Repr(source_type)} source=\{text} diagnostics=\{Repr(result.diagnostics())}",
            )
            assert_true(result.has_errors())
            assert_false(
              result
              .diagnostics()
              .iter()
              .any(d => {
                d.code is (InvalidAst | WorkBudgetExceeded | NodeBudgetExceeded)
              }),
            )
            let tree = result.tree
            tree.validate()
            let count = tree.child_count(tree.root())
            assert_true(count >= 3)
            let declaration = tree.child_at(tree.root(), count - 2)
            guard tree.data(declaration) is VariableStatement(Let, entries) else {
              fail("export consumed let anchor")
            }
            assert_eq(entries.length(), 1)
            guard tree.data(tree.list_at(entries, 0))
              is VariableDeclarator(name, Some(value)) else {
              fail("anchor payload changed")
            }
            assert_eq(tree.raw_text(name), b"anchor")
            assert_eq(tree.raw_text(value), b"1")
            assert_eq(
              tree.kind(tree.child_at(tree.root(), count - 1)),
              DebuggerStatement,
            )
            policies += 1
            anchors += 2
          }
        }
      }
    }
  }
  println(
    "static-export-recovery sources=16 policies=\{policies} anchors=\{anchors}",
  )
}

///|
test "export work depth and node stops return intact owning source and root metadata" {
  let source = export_test_source(
    "export default async function* f(a=1){yield await x;}export {a} from 'm' with {type:'json',mode:'strict'};",
  )
  let mut checks = 0
  for max_work in [0, 1, 8, 32, 64, 128] {
    for tokens in [false, true] {
      let result = @parser.parse(source, lang=JavaScript, tokens~, max_work~)
      assert_true(result.has_errors())
      result.tree.validate()
      assert_eq(result.source().bytes(), source.bytes())
      assert_eq(result.tree.source_type(), Module)
      checks += 1
    }
  }
  for max_nodes in [1, 2, 4, 8] {
    let result = @parser.parse(source, lang=JavaScript, max_nodes~)
    assert_true(result.has_errors())
    result.tree.validate()
    assert_eq(result.source().bytes(), source.bytes())
    checks += 1
  }
  println("static-export-budgets owning-checks=\{checks}")
}
