///|
test "strip budgets report only input byte coordinates and never publish partial output" {
  let source = strip_input(
    b"const f = <T,>(x: T) => <Item<Box<T>>>{x as T}</Item>;",
  )
  let checks : Array[(@ts.StripResult, @ts.Code)] = [
    (
      @ts.strip_types(source, lang=Tsx, max_work=source.length()),
      WorkBudgetExceeded,
    ),
    (@ts.strip_types(source, lang=Tsx, max_depth=1), WorkBudgetExceeded),
    (@ts.strip_types(source, lang=Tsx, max_nodes=1), NodeBudgetExceeded),
    (@ts.strip_types(source, lang=Tsx, max_extras=0), NodeBudgetExceeded),
    (@ts.strip_types(source, lang=Tsx, max_scratch=0), ScratchBudgetExceeded),
  ]
  for (result, code) in checks {
    assert_true(result.output is None)
    assert_eq(result.diagnostics()[0].code, code)
    assert_eq(result.source.bytes(), source.bytes())
    for issue in result.diagnostics() {
      assert_true(source.slice(issue.span) is Some(_))
    }
  }
}

///|
test "strip mutations around typed syntax either reparse or return owning diagnostics" {
  let cases : Array[(@ts.Lang, Bytes)] = [
    (TypeScript, b"export const f = <T,>(x: T): T => work<Box<T>>(x! as T);"),
    (
      Tsx,
      b"const f = <T,>(x: T) => <Item<Box<T>> a={x!}>{work<T>(x as T)}</Item>;",
    ),
  ]
  let mut emitted = 0
  let mut rejected = 0
  for (lang, original) in cases {
    for offset in 0..<original.length() {
      if !(original[offset] is (b'<' | b'>' | b':' | b',' | b'{' | b'}' | b'!')) {
        continue
      }
      for replacement in [b' ', b'/', b'<', b'>', b'\xff'] {
        if replacement == original[offset] {
          continue
        }
        let bytes = Bytes::from_array(
          Array::makei(original.length(), index => {
            if index == offset {
              replacement
            } else {
              original[index]
            }
          }),
        )
        let source = strip_input(bytes)
        let result = @ts.strip_types(source, lang~)
        let detail = "offset \{offset}, byte \{replacement.to_int()}: \{Repr(result.diagnostics())}"
        assert_eq(result.source.bytes(), bytes)
        if result.output is Some(output) {
          assert_true(result.diagnostics().is_empty(), msg=detail)
          let again = @ts.strip_types(strip_input(output), lang=result.lang)
          assert_eq(again.output.unwrap(), output, msg=detail)
          emitted += 1
        } else {
          assert_false(result.diagnostics().is_empty(), msg=detail)
          assert_false(
            result.diagnostics().any(issue => issue.code == InvalidAst),
            msg=detail,
          )
          for issue in result.diagnostics() {
            assert_true(source.slice(issue.span) is Some(_), msg=detail)
          }
          rejected += 1
        }
      }
    }
  }
  assert_true(emitted > 0)
  assert_true(rejected > 0)
  println("strip mutations emitted=\{emitted} rejected=\{rejected}")
}

///|
test "strip output budget covers unchanged files, masks and inserted punctuation" {
  let inputs : Array[(@ts.Lang, Bool, Bytes)] = [
    (JavaScript, false, b"let value = 1;"),
    (TypeScript, false, b"let value: number = 1;"),
    (TypeScript, true, b"declare const value: number;"),
    (TypeScript, false, b"function f() { return <number>\n1; }"),
    (Tsx, false, b"const view = <Box<T> item={x!}/>;"),
  ]
  for (lang, declaration_file, bytes) in inputs {
    let source = strip_input(bytes)
    let baseline = @ts.strip_types(source, lang~, declaration_file~)
    assert_true(
      baseline.output is Some(_),
      msg="\{Repr(baseline.diagnostics())}",
    )
    let size = baseline.output.unwrap().length()
    assert_eq(
      @ts.strip_types(source, lang~, declaration_file~, max_output=size).output,
      baseline.output,
    )
    let rejected = @ts.strip_types(
      source,
      lang~,
      declaration_file~,
      max_output=size - 1,
    )
    assert_true(rejected.output is None)
    assert_eq(rejected.diagnostics()[0].code, @ts.Code::OutputBudgetExceeded)
    assert_true(source.slice(rejected.diagnostics()[0].span) is Some(_))
  }
  let empty = strip_input(b"")
  assert_eq(
    @ts.strip_types(empty, lang=JavaScript, max_output=0).output.unwrap(),
    b"",
  )
  let negative = @ts.strip_types(empty, lang=JavaScript, max_output=-1)
  assert_true(negative.output is None)
  assert_eq(negative.diagnostics()[0].code, @ts.Code::OutputBudgetExceeded)
}

///|
test "deeply nested TSX types hit the native depth budget with an owning result" {
  let count = 256
  let repeated = Bytes::from_array(Array::makei(count * 4, i => b"Box<"[i % 4]))
  let closes = Bytes::from_array(Array::make(count + 2, b'>'))
  for suffix in [b"", closes + b"x</View>;"] {
    let source = strip_input(b"const node = <View<" + repeated + b"T" + suffix)
    let result = @ts.strip_types(source, lang=Tsx, max_depth=512)
    assert_true(result.output is None)
    assert_true(result.diagnostics().any(d => d.code == WorkBudgetExceeded))
    assert_false(result.diagnostics().any(d => d.code == InvalidAst))
    for issue in result.diagnostics() {
      assert_true(source.slice(issue.span) is Some(_))
    }
  }
}
