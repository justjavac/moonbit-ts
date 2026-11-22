///|
test "template printer preserves raw text nested goals tag context and grouping" {
  for
    bytes in [
      b"``;", b"`a${x}b${y}c`;", b"`a\r\nb`;", b"`\\uD800`;", b"tag`\\x${a}\\8`;",
      b"f()`x`(a).b;", b"new tag`x`();", b"new (f()`x`)();", b"new C()`x`;", b"(a?.b)`x`;",
      b"({x:1})`y`;", b"tag`a${{x:`b${y}c`}.x}d${/[}]/g.test(z)}e`;",
    ] {
    for compact in [false, true] {
      let original = @parser.parse(
        source(bytes),
        lang=JavaScript,
        preserve_parens=false,
      )
      assert_false(original.has_errors())
      let output = @codegen.print(original.tree, compact~)
      let again = @parser.parse(
        source(output),
        lang=JavaScript,
        preserve_parens=false,
      )
      assert_false(again.has_errors())
      assert_postfix_tree(original.tree, again.tree)
      assert_eq(@codegen.print(again.tree, compact~), output)
    }
  }
}

///|
test "printer refuses recovered templates and untagged undefined cooked markers" {
  for bytes in [b"`\\x`;", b"`a${b;", b"`a${b}tail"] {
    let parsed = @parser.parse(source(bytes), lang=JavaScript)
    assert_true(parsed.has_errors())
    expect_print_error(parsed.tree)
  }
}
