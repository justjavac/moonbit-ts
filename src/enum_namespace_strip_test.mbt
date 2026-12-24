///|
test "ambient enums and type-only namespaces erase as whole declarations" {
  let source = strip_input(
    b"declare enum E { A, B = 2 }\r\nexport declare const enum F { X = 1 }\r\nexport namespace N.A { export interface T {} declare const x: string; namespace B { type Key = string; } }\r\ndeclare module 'pkg' { export const x: number; }\r\nconst keep: N.A.T = {};",
  )
  let result = @ts.strip_types(source, lang=TypeScript)
  assert_eq(
    result.diagnostics().length(),
    0,
    msg="\{Repr(result.diagnostics())}",
  )
  let output = result.output.unwrap()
  assert_eq(output.length(), source.length())
  let original = source.bytes()
  for i in 0..<original.length() {
    if original[i] is (b'\r' | b'\n') {
      assert_eq(output[i], original[i])
    }
  }
  let candidate = @ts.parse(strip_input(output), lang=JavaScript)
  assert_false(candidate.has_errors())
  assert_eq(candidate.tree.child_count(candidate.tree.root()), 1)
  assert_eq(
    @ts.strip_types(strip_input(output), lang=JavaScript).output.unwrap(),
    output,
  )
}

///|
test "runtime declarations report their earliest source keyword without output" {
  for
    (bytes, keyword) in [
      (b"enum E { A = sideEffect() }", b"enum"),
      (b"export const enum E { A = 1 }", b"const enum"),
      (b"export namespace N.Inner { export let value = 1; }", b"namespace"),
      (b"module N { namespace Inner { export const enum E { A } } }", b"module"),
      (b"namespace N { export let x: number; } enum E { A }", b"namespace"),
      (b"class C { constructor(public x: number) {} } enum E {}", b"public"),
    ] {
    let source = strip_input(bytes)
    let parsed = @ts.parse(source, lang=TypeScript)
    assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
    let result = @ts.strip_types(source, lang=TypeScript)
    assert_true(result.output is None)
    assert_eq(result.diagnostics().length(), 1)
    let diagnostic = result.diagnostics()[0]
    assert_eq(diagnostic.code, @ts.Code::UnsupportedSyntax)
    assert_eq(source.slice(diagnostic.span).unwrap(), keyword)
  }
}

///|
test "declaration files erase global augmentations and implicit ambient namespaces" {
  let source = strip_input(
    b"export {};\r\ndeclare global { interface Window { name: string } }\r\nnamespace API { export const version: string; enum Code { Good } }",
  )
  let result = @ts.strip_types(source, lang=TypeScript, declaration_file=true)
  assert_eq(
    result.diagnostics().length(),
    0,
    msg="\{Repr(result.diagnostics())}",
  )
  let output = result.output.unwrap()
  assert_eq(output.length(), source.length())
  assert_true(output.iter().all(byte => byte is (b' ' | b'\r' | b'\n')))
}
