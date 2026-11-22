///|
test "generated template raw and tag forms keep every quasi through canonical output" {
  let parts = ["", "a", "\\n", "\\uD800", "中", "\\${x}"]
  let mut checked = 0
  for head in parts {
    for tail in parts {
      for tag in ["", "tag", "f()"] {
        let original = @parser.parse(
          source(@utf8.encode(tag + "`" + head + "${a}" + tail + "`;")),
          lang=JavaScript,
          preserve_parens=false,
        )
        assert_false(original.has_errors())
        for compact in [false, true] {
          let output = @codegen.print(original.tree, compact~)
          let again = @parser.parse(
            source(output),
            lang=JavaScript,
            preserve_parens=false,
          )
          assert_false(again.has_errors())
          assert_postfix_tree(original.tree, again.tree)
          assert_eq(@codegen.print(again.tree, compact~), output)
          checked += 1
        }
      }
    }
  }
  assert_eq(checked, 216)
}
