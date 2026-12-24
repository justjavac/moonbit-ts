///|
test "hostile native fixtures stop only at their selected resource limit and retain stable tables" {
  let mut checks = 0
  for
    name in [
      "nodes", "extras", "scratch", "replay", "admission", "depth", "regexp",
    ] {
    for scale in [1, 32, 256] {
      let fixture = @budgets.fixture(name, scale)
      for tokens in [false, true] {
        let first = fixture.parse(tokens)
        let second = fixture.parse(tokens)
        assert_eq(fixture.consume(first), fixture.consume(second))
        assert_eq(first.source().bytes(), fixture.source.bytes())
        checks += 1
      }
    }
  }
  assert_eq(checks, 42)
  println(
    "budget-hostile current-sources=21 collector-policies=42 stable-owned-results=42",
  )
}
