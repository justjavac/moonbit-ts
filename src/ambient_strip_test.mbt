///|
test "strip ambient declarations and overload signatures with one live implementation" {
  let source = strip_input(
    b"declare const globalName: string;\r\nexport function f(x: number): number;\r\nexport function f(x: number) { return x; }\r\nconst value = f(42);",
  )
  let result = @ts.strip_types(source, lang=TypeScript)
  let bytes = result.output.unwrap()
  assert_eq(bytes.length(), source.length())
  let parsed = @ts.parse(strip_input(bytes), lang=JavaScript)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  assert_eq(parsed.tree.child_count(parsed.tree.root()), 2)
  assert_eq(
    @ts.strip_types(strip_input(bytes), lang=JavaScript).output.unwrap(),
    bytes,
  )
  let bad = @ts.strip_types(
    strip_input(b"function orphan(): number;"),
    lang=TypeScript,
  )
  assert_true(bad.output is None)
  assert_true(bad.diagnostics().length() > 0)
}

///|
test "strip declaration-file grammar preserves byte count, BOM and original newlines" {
  let source = strip_input(
    b"\xef\xbb\xbfexport const n: number;\r\nexport function f(): number;\xe2\x80\xa8",
  )
  let result = @ts.strip_types(source, lang=TypeScript, declaration_file=true)
  assert_eq(
    result.diagnostics().length(),
    0,
    msg="\{Repr(result.diagnostics())}",
  )
  let erased = result.output.unwrap()
  assert_eq(
    erased, b"\xef\xbb\xbf                       \r\n                            \xe2\x80\xa8",
  )
  assert_eq(erased.length(), source.length())
  assert_eq(result.source_type, @ts.SourceType::Module)
  assert_false(@ts.parse(strip_input(erased), lang=JavaScript).has_errors())
  let bad = @ts.strip_types(
    strip_input(b"export function f() {}"),
    lang=TypeScript,
    declaration_file=true,
  )
  assert_true(bad.output is None)
}
