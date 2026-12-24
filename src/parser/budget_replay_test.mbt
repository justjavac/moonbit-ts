///|
test "public source admission does not make repeated speculative string and template scans free" {
  for (head, tail) in [("async(a='", "')"), ("async(a=`", "`)")] {
    let text = StringBuilder()
    text.write_string(head)
    for _ in 0..<4096 {
      text.write_string("x")
    }
    text.write_string(tail)
    let source = input(@utf8.encode(text.to_string()))
    let complete = @parser.parse(source, lang=JavaScript, source_type=Script)
    assert_false(complete.has_errors())
    let limited = @parser.parse(
      source,
      lang=JavaScript,
      source_type=Script,
      max_work=source.length() + 200,
    )
    assert_true(
      limited.diagnostics().any(issue => issue.code == WorkBudgetExceeded),
      msg="a complete 4096-byte candidate replay escaped the work limit",
    )
    assert_eq(limited.tree.node_count(), 1)
    assert_eq(limited.tree.flags(limited.tree.root()), @ast.RECOVERED)
    assert_eq(limited.source().bytes(), source.bytes())
    limited.tree.validate()
    complete.tree.validate()
  }
  println("budget-probe public-replay-sources=2 owning-limit-roots=2")
}
