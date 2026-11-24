///|
test "nested duplicate conflicts retain earlier captures across inner alternatives" {
  // Node 24.1.0 accepts the nested alternatives below. 22.2.1.4 gives no
  // disjoint alternative containing both the earlier and later same-name group.
  for
    pattern in [
      b"(?<a>x)(?:(?<b>x)|(?:(?<a>x)|(?<a>x)))", b"(?=(?<a>x)(?:(?<b>x)|(?:(?<a>x)|(?<a>x))))",
      b"(?<=(?<a>x)(?:(?<b>x)|(?:(?<a>x)|(?<\\u0061>x))))", b"(?:(?<a>x)|(?<b>x)(?:(?<b>x)|(?<b>x)))",
    ] {
    for flags in [0U, 32U, 64U] {
      let result = check_pattern(pattern, flags)
      assert_eq(result.status(), @regexp.RegExpStatus::Invalid)
      assert_eq(result.diagnostics()[0].code, @regexp.RegExpCode::DuplicateName)
    }
  }
  assert_eq(
    check_pattern(b"(?<a>x)|(?:(?<b>x)|(?:(?<a>x)|(?<a>x)))", 32U).status(),
    @regexp.RegExpStatus::Valid,
  )
  println(
    "regexp-captures nested-VM-false-positive-regressions=12 valid-control=1",
  )
}
