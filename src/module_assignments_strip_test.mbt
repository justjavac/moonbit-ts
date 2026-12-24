///|
test "runtime module assignments return equals diagnostics and no partial output" {
  for
    (bytes, marker) in [
      (b"import Host = require('pkg'); const live = 42;", 12),
      (b"export import Alias /* keep */ = Namespace.Value; enum Later {}", 31),
      (b"import type Api = Namespace.Type; export type { Api };", 16),
      (b"export = 1; enum Later {}", 7),
    ] {
    let source = strip_input(bytes)
    let result = @ts.strip_types(source, lang=TypeScript)
    assert_true(result.output is None)
    assert_eq(result.diagnostics().length(), 1)
    let issue = result.diagnostics()[0]
    assert_eq(issue.code, @ts.Code::UnsupportedSyntax)
    assert_eq(issue.span.start, marker)
    assert_eq(source.slice(issue.span).unwrap(), b"=")
  }
}

///|
test "declaration-file and declared external modules erase module assignments" {
  let file = strip_input(b"import Api = require('pkg');\r\nexport = Api;")
  let result = @ts.strip_types(
    file,
    lang=TypeScript,
    source_type=CommonJs,
    declaration_file=true,
  )
  assert_eq(
    result.diagnostics().length(),
    0,
    msg="\{Repr(result.diagnostics())}",
  )
  assert_eq(result.output.unwrap().length(), file.length())
  assert_true(
    result.output.unwrap().iter().all(byte => byte is (b' ' | b'\r' | b'\n')),
  )
  let module_text = strip_input(
    b"declare module 'pkg' { import X = require('dependency'); export = X; }\nconst live = 42;",
  )
  let result = @ts.strip_types(module_text, lang=TypeScript)
  assert_eq(
    result.diagnostics().length(),
    0,
    msg="\{Repr(result.diagnostics())}",
  )
  let again = @ts.parse(strip_input(result.output.unwrap()), lang=JavaScript)
  assert_false(again.has_errors())
  assert_eq(again.tree.child_count(again.tree.root()), 1)
}
