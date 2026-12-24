///|
test "ambient functions and overload signatures have no body child" {
  let source = input(
    b"declare const a: number; declare function get<T>(key: string): T; export function read(x: string): string; export function read(x: string) { return x; }",
  )
  let result = @parser.parse(source, lang=TypeScript)
  assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
  let tree = result.tree
  tree.validate()
  let ambient = tree.child_at(tree.root(), 1)
  guard tree.data(ambient) is AmbientDeclaration(signature) &&
    tree.data(signature)
    is FunctionSignature(Some(name), types, params, Some(annotation)) else {
    fail("ambient function signature required")
  }
  assert_eq(tree.raw_text(name), b"get")
  assert_eq(tree.child_count(signature), 4)
  assert_eq(tree.child_at(signature, 0), name)
  assert_eq(tree.child_at(signature, 1), tree.list_at(types, 0))
  assert_eq(tree.child_at(signature, 2), tree.list_at(params, 0))
  assert_eq(tree.child_at(signature, 3), annotation)
  let overload = tree.child_at(tree.child_at(tree.root(), 2), 0)
  let actual = tree.child_at(tree.child_at(tree.root(), 3), 0)
  assert_eq(tree.kind(overload), FunctionSignature)
  assert_eq(tree.kind(actual), FunctionDeclaration)
}

///|
test "ambient syntax validates adjacency and rejects runtime initializers or bodies" {
  for
    bytes in [
      b"function f(x: number): number; function g(x: number) { return x; }", b"function f(x: number): number; const boundary = 1; function f(x: number) { return x; }",
      b"export function f(x: number): number; function f(x: number) { return x; }",
      b"declare function f(x = 1): void; let tail: number;", b"declare function f(): void {}",
      b"declare let n = run();", b"declare const n: number = 1;", b"declare class C { static { run(); } }",
      b"declare class C { method() { run(); } }",
    ] {
    let result = @parser.parse(input(bytes), lang=TypeScript)
    assert_true(result.has_errors(), msg="\{Repr(bytes)}")
    assert_false(result.diagnostics().any(issue => issue.code == InvalidAst))
    result.tree.validate()
  }
  let valid = @parser.parse(
    input(
      b"declare const n = -1; function f(x: number): number; function \\u0066(x: number) { return x; }",
    ),
    lang=TypeScript,
  )
  assert_false(valid.has_errors(), msg="\{Repr(valid.diagnostics())}")
  let async_overload = @parser.parse(
    input(b"function f(): Promise<number>; async function f() { return 1; }"),
    lang=TypeScript,
  )
  assert_false(
    async_overload.has_errors(),
    msg="\{Repr(async_overload.diagnostics())}",
  )
}

///|
test "declaration-file syntax is explicit and orthogonal to source goal" {
  let module_source = input(
    @utf8.encode(
      "export const Ω: unique symbol; export function use(x: typeof Ω): void; export default function main(): void; interface Config { name?: string }",
    ),
  )
  let result = @parser.parse(
    module_source,
    lang=TypeScript,
    declaration_file=true,
  )
  assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
  assert_eq(result.source_type, @parser.SourceType::Module)
  assert_true(result.tree.is_declaration_file())
  result.tree.validate()
  assert_true(@parser.parse(module_source, lang=TypeScript).has_errors())
  assert_true(
    @parser.parse(
      module_source,
      lang=TypeScript,
      declaration_file=true,
      source_type=Script,
    ).has_errors(),
  )
  let script_source = input(
    b"declare const mode: string; interface Options { readonly port: number } type Key = keyof Options;",
  )
  let result = @parser.parse(
    script_source,
    lang=TypeScript,
    declaration_file=true,
    source_type=Script,
  )
  assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
  assert_eq(result.source_type, @parser.SourceType::Script)
  result.tree.validate()
  let bad = @parser.parse(
    input(b"console.log('runtime');"),
    lang=TypeScript,
    declaration_file=true,
  )
  assert_true(bad.has_errors())
  let bad_class = @parser.parse(
    input(b"export class C { field = run(); }"),
    lang=TypeScript,
    declaration_file=true,
  )
  assert_true(bad_class.has_errors())
  assert_true(
    @parser.parse(script_source, lang=JavaScript, declaration_file=true).has_errors(),
  )
}
