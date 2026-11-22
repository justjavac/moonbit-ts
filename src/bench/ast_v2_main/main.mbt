///|
fn main raise {
  guard @env.args()[1:] is [groups, reservation, samples] else {
    abort("ast_v2_main <groups> <dynamic|exact> <samples>")
  }
  let groups = @string.parse_int(groups)
  let samples = @string.parse_int(samples)
  assert_true(groups >= 1 && groups <= 4096 && samples >= 1 && samples <= 1000)
  assert_true(reservation is ("dynamic" | "exact"))
  let unit = @ast_v2.build(1, 0, 0)
  unit.validate()
  let expected_nodes = (unit.node_count() - 1) * groups + 1
  let expected_extras = unit.extras_count() * groups
  let nodes = if reservation == "exact" { expected_nodes } else { 0 }
  let extras = if reservation == "exact" { expected_extras } else { 0 }
  let retained = @ast_v2.build(groups, nodes, extras)
  retained.validate()
  assert_eq(retained.node_count(), expected_nodes)
  assert_eq(retained.extras_count(), expected_extras)
  let expected = @ast_v2.fingerprint(retained)
  let warmups = 20
  let construction = @support.measure(
    "construct",
    () => try! @ast_v2.build(groups, nodes, extras),
    tree => {
      try! assert_eq(tree.node_count(), expected_nodes)
      let checksum = @ast_v2.fingerprint(tree)
      try! assert_eq(checksum, expected)
      checksum
    },
    warmups~,
    samples~,
  ).unwrap()
  let read = @support.measure(
    "read-all-fields",
    () => @ast_v2.fingerprint(retained),
    checksum => {
      try! assert_eq(checksum, expected)
      checksum
    },
    warmups~,
    samples~,
  ).unwrap()
  let complete = @support.measure(
    "construct-read-release",
    () => @ast_v2.fingerprint(try! @ast_v2.build(groups, nodes, extras)),
    checksum => {
      try! assert_eq(checksum, expected)
      checksum
    },
    warmups~,
    samples~,
  ).unwrap()
  let report : Json = {
    "backend": "native",
    "schema_version": @ast.SCHEMA_VERSION,
    "groups": groups,
    "nodes": retained.node_count(),
    "extras": retained.extras_count(),
    "reservation": reservation,
    "reserved_payload_bytes": retained.reserved_payload_bytes(),
    "checksum": expected,
    "measurements": [construction, read, complete],
    "boundary": "Synthetic source-backed all-kind AST schema stress; construct excludes result inspection/release, read includes all typed projections/children, complete includes build/read/release; not parser or application throughput",
  }
  println(report.stringify())
}
