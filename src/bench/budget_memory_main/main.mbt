///|
async fn command(expected : Byte) -> Unit {
  let input = @stdio.stdin.read_exactly(1)
  assert_eq(input[0], expected)
}

///|
async fn main {
  guard @env.args()[1:] is [name, count, policy] else {
    abort("budget_memory_main <profile> <1..256> <off|on>")
  }
  let fixture = @budgets.fixture(name, @string.parse_int(count))
  assert_true(policy is ("off" | "on"))
  let tokens = policy == "on"
  let mut result : @ts.ParseResult? = None
  @stdio.stdout.write("ready\n")
  command(b'b')
  result = Some(fixture.parse(tokens))
  let checksum = fixture.consume(result.unwrap())
  @stdio.stdout.write("built \{checksum}\n")
  command(b'r')
  assert_eq(fixture.consume(result.unwrap()), checksum)
  result = None
  assert_true(result is None)
  @stdio.stdout.write("released\n")
  command(b'q')
}
