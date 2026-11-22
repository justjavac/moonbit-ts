///|
test "mixed expression grammar keeps all fields and canonical output across pretty compact and paren modes" {
  let cases : Array[Bytes] = [
    b"f(a?b:c,x=(y,z),tag`h${a,b?c:d}t`,{[u in v]:[w,,...x]});", b"new (a||b)(x??y).p?.(z)[q?u:/r/];++obj[x?y:z];",
    b"slot+=-((a?b:c)**d),delete f(tag`x${{a:[b,,]}.a}`),++obj[x?y:z];", b"new C((a=b)?c:(d,e)).p**(-f());",
  ]
  for bytes in cases {
    let original = @parser.parse(
      source(bytes),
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
      let retained = @parser.parse(
        source(output),
        lang=JavaScript,
        preserve_parens=true,
      )
      assert_false(retained.has_errors())
      let normalized = @parser.parse(
        source(@codegen.print(retained.tree, compact~)),
        lang=JavaScript,
        preserve_parens=false,
      )
      assert_false(normalized.has_errors())
      assert_postfix_tree(original.tree, normalized.tree)
    }
  }
}
