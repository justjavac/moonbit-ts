///|
async fn command(expected : Byte) -> Unit {
  let bytes = @stdio.stdin.read_exactly(1)
  assert_eq(bytes[0], expected)
}

///|
async fn main {
  guard @env.args()[1:] is [id, comment_policy, tokens, bulk, capacity, decoded] else {
    abort(
      "lexer_memory <id> <collect|skip> <on|off> <scalar|simd> <dynamic|hint|exact> <raw|decoded>",
    )
  }
  let fixture = @lexer.Fixture::load(id)
  let comments : @native.CommentPolicy = if comment_policy == "collect" {
    Collect
  } else {
    Skip
  }
  let bulk : @native.BulkPolicy = if bulk == "simd" { Simd } else { Scalar }
  let capacity : @lexer.Capacity = match capacity {
    "dynamic" => Dynamic
    "hint" => Hint
    "exact" => Exact
    _ => abort("invalid capacity")
  }
  let owner = @lexer.Retained(
    fixture,
    comments~,
    tokens=tokens == "on",
    bulk~,
    capacity~,
  )
  @stdio.stdout.write("ready\n")
  command(b'b')
  owner.load(count=32, decoded=decoded == "decoded")
  let sum = owner.checksum()
  @stdio.stdout.write("built \{sum}\n")
  command(b'r')
  owner.release()
  assert_eq(owner.checksum(), 0UL)
  @stdio.stdout.write("released\n")
  command(b'q')
}
