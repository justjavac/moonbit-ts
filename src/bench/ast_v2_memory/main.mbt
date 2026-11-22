///|
async fn command(expected : Byte) -> Unit {
  let bytes = @stdio.stdin.read_exactly(1)
  assert_eq(bytes[0], expected)
}

///|
/// Keep the only owning tree reference in an explicitly releasable container.
fn retain(owner : Array[@ast.Tree], exact : Bool) -> Json raise {
  let groups = 16384
  let nodes = groups * 42 + 1
  let extras = groups * 32
  let tree = @ast_v2.build(
    groups,
    if exact {
      nodes
    } else {
      0
    },
    if exact {
      extras
    } else {
      0
    },
  )
  tree.validate()
  assert_eq(tree.node_count(), nodes)
  assert_eq(tree.extras_count(), extras)
  let checksum = @ast_v2.fingerprint(tree)
  let payload_bytes = tree.reserved_payload_bytes()
  owner.push(tree)
  {
    "groups": groups,
    "nodes": nodes,
    "extras": extras,
    "checksum": checksum,
    "reserved_payload_bytes": payload_bytes,
  }
}

///|
async fn main {
  guard @env.args()[1:] is [reservation] && reservation is ("dynamic" | "exact") else {
    abort("ast_v2_memory <dynamic|exact>")
  }
  let owner : Array[@ast.Tree] = []
  @stdio.stdout.write("ready\n")
  command(b'b')
  let report = retain(owner, reservation == "exact")
  @stdio.stdout.write("built \{report.stringify()}\n")
  command(b'r')
  owner.clear()
  assert_eq(owner.length(), 0)
  @stdio.stdout.write("released\n")
  command(b'q')
}
