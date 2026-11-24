///|
fn export_test_source(text : String) -> @source.SourceText {
  @source.SourceText(
    @utf8.encode(text),
    file_id=@source.FileId::from_index(0).unwrap(),
  )
}

///|
test "static export forms across root goals optional tables and groups" {
  let forms = [
    "export {};", "const a=1;export {a};", "const a=1,b=2;export {a as x,b as y,};",
    "const a=1;export {a as default};", "const a=1;export {a as 'x-y'};", "const as=1,from=2;export {as,from};",
    "export {} from 'm';", "export {a} from 'm';", "export {default} from 'm';",
    "export {class as klass,default as d} from 'm';", "export {'x-y' as word,'' as empty} from 'm';",
    "export {a as 'x-y'} from 'm';", "export * from 'm';", "export * as ns from 'm';",
    "export * as 'x-y' from 'm';", "export * as '' from 'm';", "export {} from 'm' with {};",
    "export {a} from 'm' with {type:'json'};", "export * from 'm' with {};", "export * as ns from 'm' with {'type':'json',mode:'strict',};",
    "export {a} from '\\uD800' with {'𝒜':'\\uD800'};", "export var x=1,y=2;",
    "export let x;", "export const {a=1,b:c}=src,[d,...rest]=items;", "export function f(a=1,...rest){return a;}",
    "export function* f(){yield 1;}", "export async function f(){return await x;}",
    "export async function* f(){yield await x;}", "export class C extends B{#x=1;m(){return this.#x;}static{debugger;}}",
    "export default 1;", "export default {a:1};", "export default (a,b);", "export default async x=>await x;",
    "export default function(){}", "export default function f(){}", "export default function*(){}",
    "export default async function(){}", "export default async function*(){}", "export default\nasync function f(){}",
    "export default async\nfunction f(){}", "export default class{}", "export default class C extends B{}",
    "export default class extends B{}", "export default (function(){});", "export default (class{});",
    "export {\\u0061 as b} from 'm';", "export {'\\uD83D\\uDE00' as '𝒜'} from 'm';",
    "export {\nlet\n} from 'm';", "export {\nclass as name\n} from 'm';", "export * as\nclass from 'm';",
    "export {a as\nclass} from 'm';", "export {a as\nlet,b as\nconst} from 'm';",
    "export default\nimport('m');", "export default\nimport.meta;",
  ]
  let mut count = 0
  let mut accepted = 0
  for text in forms {
    let source = export_test_source(text)
    for goal in [@parser.SourceType::Module, Script, CommonJs] {
      for tokens in [false, true] {
        for comments in [false, true] {
          for preserve_parens in [false, true] {
            let result = @parser.parse(
              source,
              lang=JavaScript,
              source_type=goal,
              tokens~,
              comments=if comments { Collect } else { Skip },
              preserve_parens~,
            )
            errdefer println("export form goal=\{Repr(goal)} source=\{text}")
            result.tree.validate()
            if goal == Module {
              assert_false(result.has_errors())
              accepted += 1
            } else {
              assert_true(result.has_errors())
              assert_true(
                result
                .diagnostics()
                .iter()
                .any(d => d.code == InvalidModuleContext),
              )
            }
            count += 1
          }
        }
      }
    }
  }
  println(
    "static-export-forms sources=\{forms.length()} policies=\{count} accepted=\{accepted}",
  )
}

///|
test "export fields role pairs namespace source values and explicit attributes" {
  let text = "export {a as '𝒜','x-y' as default} from '\\uD800' with {type:'json'};"
  let result = @parser.parse(
    export_test_source(text),
    lang=JavaScript,
    tokens=true,
  )
  assert_false(result.has_errors())
  result.tree.validate()
  let tree = result.tree
  let declaration = tree.child_at(tree.root(), 0)
  guard tree.data(declaration)
    is ExportNamedDeclaration(
      Absent,
      specifiers,
      Present(source),
      Present(attributes),
    ) else {
    fail("export payload missing")
  }
  assert_eq(specifiers.length(), 2)
  assert_eq(attributes.length(), 1)
  assert_eq(tree.child_count(declaration), 4)
  assert_eq(tree.child_at(declaration, 2), source)
  let first = tree.list_at(specifiers, 0)
  guard tree.data(first) is ExportSpecifier(origin, exported) else {
    fail("specifier fields missing")
  }
  assert_eq(tree.identifier_role(origin), Name)
  assert_eq(tree.raw_text(origin), b"a")
  assert_eq(tree.kind(exported), StringLiteral)
  assert_eq(tree.raw_text(exported), @utf8.encode("'𝒜'"))
  assert_eq(tree.span(declaration), {
    start: 0,
    end: @utf8.encode(text).length(),
  })
  let local_result = @parser.parse(
    export_test_source("const a=1;export{a as default};"),
    lang=JavaScript,
  )
  assert_false(local_result.has_errors())
  let local_tree = local_result.tree
  let local_declaration = local_tree.child_at(local_tree.root(), 1)
  guard local_tree.data(local_declaration)
    is ExportNamedDeclaration(Absent, local_specs, Absent, Absent) else {
    fail("local fields missing")
  }
  guard local_tree.data(local_tree.list_at(local_specs, 0))
    is ExportSpecifier(reference, name) else {
    fail("local role pair missing")
  }
  assert_eq(local_tree.identifier_role(reference), Reference)
  assert_eq(local_tree.identifier_role(name), Name)
  println(
    "static-export-payload specifiers=2 attributes=1 children=4 role-checks=3 utf8-spans=1",
  )
}

///|
test "default export anonymous declarations stay declarations and grouped functions stay expressions" {
  for
    (text, kind, anonymous) in [
      ("export default function(){}", @ast.NodeKind::FunctionDeclaration, true),
      ("export default async function*(){}", FunctionDeclaration, true),
      ("export default function named(){}", FunctionDeclaration, false),
      ("export default class{}", ClassDeclaration, true),
      ("export default class Named{}", ClassDeclaration, false),
      ("export default (function(){});", FunctionExpression, true),
      ("export default (class{});", ClassExpression, true),
    ] {
    let result = @parser.parse(
      export_test_source(text),
      lang=JavaScript,
      preserve_parens=false,
    )
    assert_false(result.has_errors())
    let wrapper = result.tree.child_at(result.tree.root(), 0)
    guard result.tree.data(wrapper) is ExportDefaultDeclaration(body) else {
      fail("default body missing")
    }
    assert_eq(result.tree.kind(body), kind)
    match result.tree.data(body) {
      FunctionDeclaration(name, _, _, _, _)
      | FunctionExpression(name, _, _, _, _)
      | ClassDeclaration(name, _, _)
      | ClassExpression(name, _, _) => assert_eq(name is None, anonymous)
      _ => fail("unexpected default kind")
    }
  }
  let broken = @parser.parse(
    export_test_source("export function(){};export class{};"),
    lang=JavaScript,
  )
  assert_true(broken.has_errors())
  println("static-export-default identities=7 ordinary-anonymous-rejected=2")
}

///|
test "static export negative local names resources escaped structure and invalid attributes" {
  let sources = [
    "export;", "export default;", "export default using resource=src;", "export using resource=src;",
    "export function(){}", "export class{}", "export async\nfunction f(){}", "export {class};",
    "export {await};", "export {yield};", "export {'x'};", "export {a as};", "export {a as 'x'} with {};",
    "export *;", "export * as;", "export * as ns;", "export * from 1;", "export {a} from 1;",
    "export {} with {};", "export * from 'm' with {type:1};", "export {} from 'm' with {type:'x',type:'y'};",
    "export {} from 'm' with {type:'x','t\\u0079pe':'y'};", "export {'\\uD800'} from 'm';",
    "export {'\\uDC00' as x} from 'm';", "export {a as '\\uD800'} from 'm';", "export * as '\\uD800' from 'm';",
    "export {a} fr\\u006fm 'm';", "export {a a\\u0073 b} from 'm';", "export d\\u0065fault 1;",
    "export var;", "export const x;", "export {} from 'm' w\\u0069th {};",
  ]
  for text in sources {
    for tokens in [false, true] {
      for preserve_parens in [false, true] {
        let result = @parser.parse(
          export_test_source(text),
          lang=JavaScript,
          tokens~,
          preserve_parens~,
        )
        errdefer println("negative export source=\{text}")
        assert_true(result.has_errors())
        result.tree.validate()
      }
    }
  }
  println(
    "static-export-negative sources=\{sources.length()} policies=\{sources.length()*4}",
  )
}
