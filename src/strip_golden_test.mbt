///|
test "golden JS TS and TSX preserve original bytes and line positions through source views" {
  let cases : Array[(@ts.Lang, Bytes, Bytes, Bytes)] = [
    (
      JavaScript,
      b"\xef\xbb\xbf#!/usr/bin/env node\r\n/* keep */let \xce\xa9=1;\r\n",
      b"\xef\xbb\xbf#!/usr/bin/env node\r\n/* keep */let \xce\xa9=1;\r\n",
      b"let \xce\xa9 = 1;",
    ),
    (
      TypeScript,
      b"// keep\r\nlet \xce\xa9: /* hide\xe2\x80\xa8*/ T = '\xce\xa9';\r\n",
      b"// keep\r\nlet \xce\xa9         \xe2\x80\xa8     = '\xce\xa9';\r\n",
      b"let \xce\xa9 = '\xce\xa9';",
    ),
    (
      Tsx,
      b"const node = <View<\r\nT>>\xce\xa9 &amp;{value as T}</View>;\r\n",
      b"const node = <View \r\n  >\xce\xa9 &amp;{value     }</View>;\r\n",
      b"const node = <View>\xce\xa9 &amp;{value}</View>;",
    ),
    (
      Jsx,
      b"const node = <View>\xce\xa9 &amp;\r\n{value}</View>;\r\n",
      b"const node = <View>\xce\xa9 &amp;\r\n{value}</View>;\r\n",
      b"const node = <View>\xce\xa9 &amp;\r\n{value}</View>;",
    ),
  ]
  for (lang, input, expected, golden) in cases {
    let storage = b"prefix" + input + b"suffix"
    let source = strip_input(storage[6:6 + input.length()])
    let original_lines = @ts.LineMap(source)
    for source_type in [@ts.SourceType::Script, CommonJs, Module] {
      let strip = @ts.strip_types(source, lang~, source_type~)
      assert_eq(
        strip.diagnostics().length(),
        0,
        msg="\{Repr(strip.diagnostics())}",
      )
      assert_eq(strip.output.unwrap(), expected, msg="\{Repr(lang)}")
      assert_eq(strip.source.file_id(), source.file_id())
      assert_eq(strip.source.generation(), source.generation())
      let erased_source = strip_input(strip.output.unwrap())
      let erased_lines = @ts.LineMap(erased_source)
      assert_eq(erased_lines.line_count(), original_lines.line_count())
      for line in 0..<original_lines.line_count() {
        assert_eq(
          erased_lines.line_start(line),
          original_lines.line_start(line),
        )
      }
      let reparsed = @ts.parse(erased_source, lang=strip.lang, source_type~)
      let canonical = @ts.parse(
        strip_input(golden),
        lang=strip.lang,
        source_type~,
      )
      assert_false(reparsed.has_errors())
      assert_false(canonical.has_errors())
      assert_eq(reparsed.tree.source_type(), source_type)
      assert_eq(
        @ts.print(reparsed.tree, compact=true),
        @ts.print(canonical.tree, compact=true),
      )
      assert_eq(
        @ts.strip_types(erased_source, lang=strip.lang, source_type~).output.unwrap(),
        expected,
      )
    }
  }
}

///|
test "catch annotations round trip as TypeScript and erase without changing bindings" {
  let source = strip_input(
    b"try { throw err; } catch ({message}: /* keep */ unknown) { log(message); }",
  )
  for
    (lang, output_lang) in [
      (@ts.Lang::TypeScript, @ts.Lang::JavaScript),
      (Tsx, Jsx),
    ] {
    let parsed = @ts.parse(source, lang~)
    assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
    parsed.tree.validate()
    for compact in [false, true] {
      let printed = @ts.print(parsed.tree, compact~, comments=parsed.comments())
      let again = @ts.parse(strip_input(printed), lang~)
      assert_false(again.has_errors(), msg="\{Repr(again.diagnostics())}")
      assert_eq(
        @ts.print(again.tree, compact~, comments=again.comments()),
        printed,
      )
    }
    let result = @ts.strip_types(source, lang~)
    assert_eq(result.lang, output_lang)
    assert_eq(
      result.output.unwrap(),
      b"try { throw err; } catch ({message}                    ) { log(message); }",
    )
  }
  assert_true(@ts.parse(source, lang=JavaScript).has_errors())
  let malformed = strip_input(b"try {} catch (error:) {} const tail = 1;")
  let parsed = @ts.parse(malformed, lang=TypeScript)
  parsed.tree.validate()
  assert_eq(parsed.tree.child_count(parsed.tree.root()), 2)
  let stripped = @ts.strip_types(malformed, lang=TypeScript)
  assert_true(stripped.output is None)
  assert_false(stripped.diagnostics().any(d => d.code == InvalidAst))
}
