///|
test "semantic round trip compares payload changes even with identical node counts" {
  for
    (original, changed) in [
      (b"const f=async()=>x;", b"const f=()=>x;"),
      (b"const x=true;", b"const x=false;"),
      (b"const x=1;", b"let x=1;"),
      (b"({m(){}});", b"({get m(){}});"),
      (b"a+b;", b"a-b;"),
    ] {
    let before = function_source(original)
    let after = function_source(changed)
    assert_eq(before.tree.node_count(), after.tree.node_count())
    try @exprcheck.verify_round_trip(before, after) catch {
      _ => ()
    } noraise {
      _ => fail("different complete payloads were accepted")
    }
  }
  @exprcheck.verify_round_trip(
    function_source(b"const f=async()=>x;"),
    function_source(b"const f = async () => x ;"),
  )
}
