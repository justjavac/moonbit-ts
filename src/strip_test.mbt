///|
fn strip_input(bytes : BytesView) -> @ts.SourceText {
  @ts.SourceText(bytes, file_id=@ts.FileId::from_index(4).unwrap())
}

///|
test "facade strips type syntax without enforcing the annotation" {
  let source = strip_input(b"const x: number = 'text';")
  let result = @ts.strip_types(source, lang=TypeScript, source_type=Module)
  assert_eq(result.output.unwrap(), b"const x         = 'text';")
  assert_eq(result.diagnostics().length(), 0)
  assert_eq(result.source_type, @ts.SourceType::Module)
  assert_eq(result.lang, @ts.Lang::JavaScript)
  assert_eq(result.source.file_id(), source.file_id())
}

///|
test "assertion repairs retain the original arithmetic, restricted return and ASI structure" {
  let source = strip_input(
    b"function f(a: number,b: number,c: number){return a+b as number*c;} function g(){return <number>\n42;} f as unknown\n(function() {})();",
  )
  let result = @ts.strip_types(source, lang=TypeScript, source_type=CommonJs)
  assert_eq(
    result.diagnostics().length(),
    0,
    msg="\{Repr(result.diagnostics())}",
  )
  let output = result.output.unwrap()
  let parsed = @ts.parse(
    strip_input(output),
    lang=JavaScript,
    source_type=CommonJs,
  )
  assert_false(parsed.has_errors())
  assert_eq(parsed.tree.child_count(parsed.tree.root()), 4)
  let function = parsed.tree.child_at(parsed.tree.root(), 0)
  guard parsed.tree.data(function) is FunctionDeclaration(_, _, _, _, body) else {
    fail("function required")
  }
  let statement = parsed.tree.child_at(body, 0)
  guard parsed.tree.data(statement) is ReturnStatement(Some(expression)) &&
    parsed.tree.data(expression) is BinaryExpression(left, _, Multiply) &&
    parsed.tree.data(left) is ParenthesizedExpression(sum) else {
    fail("grouped sum required")
  }
  assert_true(parsed.tree.data(sum) is BinaryExpression(_, _, Add))
  let function = parsed.tree.child_at(parsed.tree.root(), 1)
  guard parsed.tree.data(function) is FunctionDeclaration(_, _, _, _, body) else {
    fail("function required")
  }
  assert_true(
    parsed.tree.data(parsed.tree.child_at(body, 0)) is ReturnStatement(Some(_)),
  )
}

///|
test "grouping an erased string assertion does not create a directive or attach to the preceding expression" {
  let source = strip_input(
    b"function f() {'use strict' as string; return this;} let x = 0; f\n'not a directive' satisfies string;",
  )
  let result = @ts.strip_types(source, lang=TypeScript, source_type=CommonJs)
  assert_eq(
    result.diagnostics().length(),
    0,
    msg="\{Repr(result.diagnostics())}",
  )
  let parsed = @ts.parse(
    strip_input(result.output.unwrap()),
    lang=JavaScript,
    source_type=CommonJs,
  )
  let root = parsed.tree.root()
  assert_eq(parsed.tree.child_count(root), 4)
  guard parsed.tree.data(parsed.tree.child_at(root, 0))
    is FunctionDeclaration(_, _, _, _, body) else {
    fail("function required")
  }
  assert_eq(
    parsed.tree.flags(parsed.tree.child_at(body, 0)) & @ts.DIRECTIVE,
    0U,
  )
}

///|
test "arrow delimiter repairs retain original CRLF and Unicode line separator bytes" {
  let source = strip_input(b"const f = async <\r\nT>(x:T):\xe2\x80\xa8T => x;")
  let result = @ts.strip_types(source, lang=TypeScript)
  assert_eq(
    result.diagnostics().length(),
    0,
    msg="\{Repr(result.diagnostics())}",
  )
  let output = result.output.unwrap()
  assert_eq(output, b"const f = async ( \r\n   x  )=> \xe2\x80\xa8     x;")
}

///|
test "generic arrow prefix retains a restricted return argument" {
  let source = strip_input(b"function f(){return <\nT>(x:T)=>x;}")
  let result = @ts.strip_types(source, lang=TypeScript)
  assert_eq(
    result.diagnostics().length(),
    0,
    msg="\{Repr(result.diagnostics())}",
  )
  assert_eq(result.output.unwrap(), b"function f(){return ( \n   x  )=>x;}")
}

///|
test "runtime projection retains optional chains, defaults, rest and template values" {
  let source = strip_input(
    b"function f<T>(this: unknown, x:T = get<T>()!, ...r:T[]):T { return x; } const k = foo?.<Result>(3)!?.name; const t = tag<T>`abc${k!}`;",
  )
  let result = @ts.strip_types(source, lang=TypeScript)
  assert_eq(
    result.diagnostics().length(),
    0,
    msg="\{Repr(result.diagnostics())}",
  )
  assert_true(result.output is Some(_))
}

///|
test "TSX strip keeps JSX text, entities, quotes and original line endings" {
  let source = strip_input(
    b"const view = <UI.List<Wrap<Row>> title=' as T &amp; '>Hi &lt;\r\n{rows[0]! as Row}</UI.List>;",
  )
  for source_type in [@ts.SourceType::Module, Script, CommonJs] {
    let result = @ts.strip_types(source, lang=Tsx, source_type~)
    assert_eq(
      result.diagnostics().length(),
      0,
      msg="\{Repr(result.diagnostics())}",
    )
    assert_eq(result.lang, @ts.Lang::Jsx)
    assert_eq(result.source_type, source_type)
    let output = result.output.unwrap()
    assert_eq(
      output, b"const view = <UI.List            title=' as T &amp; '>Hi &lt;\r\n{rows[0]        }</UI.List>;",
    )
    let emitted = strip_input(output)
    let again = @ts.strip_types(emitted, lang=Jsx, source_type~)
    assert_eq(again.output.unwrap(), output)
  }
}

///|
test "TSX strip handles declaration, module and arrow syntax and rejects non-erasable input" {
  let source = strip_input(
    b"import type { Row } from 'model'; export const render = async <T,>(item: T): Promise<T> => <Row<T> v={get<T>(item)!}/>;",
  )
  let result = @ts.strip_types(source, lang=Tsx)
  assert_eq(
    result.diagnostics().length(),
    0,
    msg="\{Repr(result.diagnostics())}",
  )
  assert_true(result.output is Some(_))
  for
    text in [
      b"const x = <T>(x: T) => x;", b"const x = <T>other;", b"const x = <Item<T>>{value as T</Item>;",
      b"enum Mode { A }; const el = <App value={Mode.A}/>;",
    ] {
    let result = @ts.strip_types(strip_input(text), lang=Tsx)
    assert_true(result.output is None, msg="\{Repr(text)}")
    assert_true(result.diagnostics().length() > 0)
    assert_false(result.diagnostics().any(d => d.code == InvalidAst))
  }
}

///|
test "parse errors, unsupported languages and budget stops have no partial output" {
  let broken = @ts.strip_types(strip_input(b"const x: = 1"), lang=TypeScript)
  let bad_encoding = @ts.strip_types(strip_input(b"// \xff"), lang=TypeScript)
  let jsx = @ts.strip_types(
    strip_input(b"<div/>"),
    lang=Tsx,
    declaration_file=true,
  )
  let limited = @ts.strip_types(
    strip_input(b"const x: number = 1"),
    lang=TypeScript,
    max_work=1,
  )
  for result in [broken, bad_encoding, jsx, limited] {
    assert_true(result.output is None)
    assert_true(result.diagnostics().length() > 0)
    let span = result.diagnostics()[0].span
    assert_true(result.source.slice(span) is Some(_))
  }
  assert_eq(limited.diagnostics()[0].code, @ts.Code::WorkBudgetExceeded)
}

///|
test "stripped output outlives the result, and plain JavaScript is unchanged" {
  let emit = () => {
    let source = strip_input(b"const x: T = 42;")
    @ts.strip_types(source, lang=TypeScript).output.unwrap()
  }
  assert_eq(emit(), b"const x    = 42;")
  let bytes = b"view:let x=42;:view"
  let view = bytes[5:bytes.length() - 5]
  let result = @ts.strip_types(
    strip_input(view),
    lang=JavaScript,
    source_type=Script,
  )
  assert_eq(result.output.unwrap(), view)
  assert_eq(result.source_type, @ts.SourceType::Script)
}
