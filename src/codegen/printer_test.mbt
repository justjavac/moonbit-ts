///|
fn source(bytes : BytesView) -> @source.SourceText {
  @source.SourceText(bytes, file_id=@source.FileId::from_index(0).unwrap())
}

///|
test "parse print parse is a fixed point for the supported subset" {
  let inputs : Array[Bytes] = [
    b"const x=(1+2)*f(3);x=x+1;", b"let x=.5,y=1.2e3; x/(y/2);", b"function f(a,b){return a+b;} f(1,2);",
    b"function f(){return // why\n1;}", b"\xef\xbb\xbf#!/bin/mbts\n// hi\nconst x=(1+2);/* \xe4\xb8\xad */x=x+1;",
    b"const s='hi\\n\xe4\xb8\xad'; // end", b"const x=6 / /* denominator */ 2;",
    b"const x=6 / // denominator\n2;", b"x/* before division *//2;",
  ]
  for compact in [false, true] {
    for bytes in inputs {
      let original = @parser.parse(source(bytes), lang=JavaScript)
      assert_false(original.has_errors())
      let printed = @codegen.print(
        original.tree,
        comments=original.comments(),
        compact~,
      )
      let reparsed = @parser.parse(source(printed), lang=JavaScript)
      assert_false(reparsed.has_errors())
      assert_eq(
        @codegen.print(reparsed.tree, comments=reparsed.comments(), compact~),
        printed,
      )
      assert_eq(reparsed.tree.node_count(), original.tree.node_count())
      assert_eq(reparsed.comments().length(), original.comments().length())
    }
  }
}

///|
test "pretty and compact output preserve arithmetic parentheses" {
  let result = @parser.parse(source(b"const x=(1+2)*3;"), lang=JavaScript)
  assert_eq(@codegen.print(result.tree), b"const x = (1 + 2) * 3;\n")
  assert_eq(@codegen.print(result.tree, compact=true), b"const x=(1+2)*3;")
}

///|
test "numeric radix separator and Annex B spelling survive raw print round trips" {
  let bytes = b"const x=0xF_F;let y=0b1_0;var z=0o077;x=1_2.3_4e-5_6;var a=077;var b=08.5;"
  let original = @parser.parse(
    source(bytes),
    lang=JavaScript,
    source_type=Script,
  )
  assert_false(original.has_errors())
  for compact in [false, true] {
    let printed = @codegen.print(original.tree, compact~)
    let reparsed = @parser.parse(
      source(printed),
      lang=JavaScript,
      source_type=Script,
    )
    assert_false(reparsed.has_errors())
    assert_eq(@codegen.print(reparsed.tree, compact~), printed)
    assert_eq(reparsed.tree.node_count(), original.tree.node_count())
  }
}

///|
test "output work limits and recovery nodes fail instead of emitting placeholder JS" {
  let valid = @parser.parse(source(b"const x=1;"), lang=JavaScript)
  try @codegen.print(valid.tree, max_output=3) catch {
    @ast.AstError::CapacityLimit => ()
    _ => fail("unexpected print error")
  } noraise {
    _ => fail("output budget was ignored")
  }
  let invalid = @parser.parse(source(b"1+;"), lang=JavaScript)
  assert_true(invalid.has_errors())
  try @codegen.print(invalid.tree) catch {
    @ast.AstError::InvalidPayload => ()
    _ => fail("unexpected print error")
  } noraise {
    _ => fail("recovery AST emitted placeholder JS")
  }
}

///|
test "UTF-16 escapes remain raw across both print modes" {
  let bytes = b"const x='\\uD800';let y='\\u{1f600}';var z='a\\\r\nb';var o='\\377';"
  let result = @parser.parse(source(bytes), lang=JavaScript, source_type=Script)
  assert_false(result.has_errors())
  for compact in [false, true] {
    let output = @codegen.print(result.tree, compact~)
    let again = @parser.parse(
      source(output),
      lang=JavaScript,
      source_type=Script,
    )
    assert_false(again.has_errors())
    assert_eq(@codegen.print(again.tree, compact~), output)
  }
}
