///|
test "typed methods and class overloads erase while retaining implementations" {
  let source = strip_input(
    b"abstract class Box<T> { constructor(x: T); public constructor(x: T) {} abstract get kind(): string; protected get item(): T { return this.value; } set item(x: T) { this.value = x; } private value!: T; read(x: number): number; read(x: string): string; public read<K>(x: K): K { return x; } }",
  )
  let parsed = @ts.parse(source, lang=TypeScript)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  parsed.tree.validate()
  let result = @ts.strip_types(source, lang=TypeScript)
  assert_eq(
    result.diagnostics().length(),
    0,
    msg="\{Repr(result.diagnostics())}",
  )
  let output = result.output.unwrap()
  let candidate = @ts.parse(strip_input(output), lang=JavaScript)
  assert_false(candidate.has_errors(), msg="\{Repr(candidate.diagnostics())}")
  let tree = candidate.tree
  guard tree.data(tree.child_at(tree.root(), 0)) is ClassDeclaration(_, _, body) else {
    fail("runtime class required")
  }
  assert_eq(tree.child_count(body), 5)
  assert_eq(
    @ts.strip_types(strip_input(output), lang=JavaScript).output.unwrap(),
    output,
  )
}

///|
test "parameter property parses and points to runtime syntax without emitting output" {
  let source = strip_input(
    b"class Point { constructor(public readonly x: number, private y: number = 0) {} }",
  )
  let parsed = @ts.parse(source, lang=TypeScript)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  parsed.tree.validate()
  let result = @ts.strip_types(source, lang=TypeScript)
  assert_true(result.output is None)
  assert_eq(result.diagnostics().length(), 1)
  let diagnostic = result.diagnostics()[0]
  assert_eq(diagnostic.code, @ts.Code::UnsupportedSyntax)
  assert_eq(source.slice(diagnostic.span).unwrap(), b"public readonly")
}

///|
test "ambient class method declarations erase as a whole while orphan signatures fail" {
  let source = strip_input(
    b"declare class Box<T> { readonly name: string; constructor(public value: T); get item(): T; } const live = 1;",
  )
  let result = @ts.strip_types(source, lang=TypeScript)
  assert_eq(
    result.diagnostics().length(),
    0,
    msg="\{Repr(result.diagnostics())}",
  )
  let js = @ts.parse(strip_input(result.output.unwrap()), lang=JavaScript)
  assert_false(js.has_errors())
  assert_eq(js.tree.child_count(js.tree.root()), 1)
  for
    bytes in [
      b"class C { f(): string; other() {} }", b"class C { f(): string; }", b"class C { abstract f(): string; }",
      b"class C { constructor(): number {} }", b"class C { f(public x: number) {} }",
    ] {
    let bad = @ts.strip_types(strip_input(bytes), lang=TypeScript)
    assert_true(bad.output is None, msg="\{Repr(bytes)}")
  }
}
