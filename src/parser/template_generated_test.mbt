///|
test "generated raw head tail and tag forms retain exact source and role metadata" {
  let parts = ["", "a", "\\n", "\\uD800", "中", "\\${x}"]
  let mut checked = 0
  for head in parts {
    for tail in parts {
      for tag in ["", "tag", "f()"] {
        for preserve_parens in [false, true] {
          let result = @parser.parse(
            input(@utf8.encode(tag + "`" + head + "${a}" + tail + "`;")),
            lang=JavaScript,
            preserve_parens~,
          )
          assert_false(result.has_errors())
          let tree = result.tree
          let node = primary(result)
          let literal = if tag == "" {
            node
          } else {
            guard tree.data(node) is TaggedTemplateExpression(_, quasi) else {
              fail("expected tagged template")
            }
            quasi
          }
          guard tree.data(literal) is TemplateLiteral(quasis, expressions) else {
            fail("expected template")
          }
          assert_eq(quasis.length(), 2)
          assert_eq(expressions.length(), 1)
          for i, expected in [head, tail] {
            guard tree.data(tree.list_at(quasis, i))
              is TemplateElement(raw, role, false) else {
              fail("expected raw quasi")
            }
            assert_eq(role, if i == 0 { Head } else { Tail })
            assert_eq(
              tree.source().slice(raw).unwrap(),
              @utf8.encode(expected)[:],
            )
          }
          assert_eq(tree.raw_text(tree.list_at(expressions, 0)), b"a")
          tree.validate()
          checked += 1
        }
      }
    }
  }
  assert_eq(checked, 216)
}
