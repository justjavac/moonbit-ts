///|
test "typed field erasure keeps emitted fields and initialization order" {
  let source = strip_input(
    b"abstract class Shape { public optional?: string; declare erased: string; protected abstract absent: string; private count!: number; readonly first: number = run(1); #hidden: string = run(2); static readonly last: number = run(3); [key: string]: unknown; }",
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
  assert_eq(output.length(), source.length())
  let candidate = @ts.parse(strip_input(output), lang=JavaScript)
  assert_false(candidate.has_errors(), msg="\{Repr(candidate.diagnostics())}")
  let tree = candidate.tree
  guard tree.data(tree.child_at(tree.root(), 0)) is ClassDeclaration(_, _, body) else {
    fail("class required")
  }
  let names = [b"optional", b"count", b"first", b"#hidden", b"last"]
  assert_eq(tree.child_count(body), names.length())
  for i, name in names {
    let element = tree.child_at(body, i)
    assert_eq(tree.raw_text(tree.child_at(element, 0)), name)
  }
}

///|
test "no prefix is erased from a JavaScript class member named with a TS contextual word" {
  let source = strip_input(
    b"class C { declare = 1; public() {} readonly = 2; override = 3; static readonly = 4; }",
  )
  let result = @ts.strip_types(source, lang=TypeScript)
  assert_eq(result.output.unwrap(), source.bytes())
}
