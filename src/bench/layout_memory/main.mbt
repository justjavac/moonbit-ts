///|
/// Each byte command is acknowledged only after the relevant ownership change.
async fn command(expected : Byte) -> Unit {
  let input = @stdio.stdin.read_exactly(1)
  assert_eq(input.length(), 1)
  assert_eq(input[0], expected)
}

///|
async fn main {
  let args = @env.args()
  guard args[1:] is [layout, groups, reserve] else {
    abort(
      "usage: layout_memory <typed|soa|interleaved> <groups> <reserve-percent>",
    )
  }
  let groups = @string.parse_int(groups)
  let reserve = @string.parse_int(reserve)
  let owner = @layout.Retained()
  @stdio.stdout.write("ready\n")
  command(b'b')
  assert_true(owner.load(layout, groups, reserve))
  guard owner.checksum() is Some(checksum) else {
    abort("fixture was not retained")
  }
  @stdio.stdout.write("built \{checksum}\n")
  command(b'r')
  owner.release()
  assert_true(owner.checksum() is None)
  @stdio.stdout.write("released\n")
  command(b'q')
}
