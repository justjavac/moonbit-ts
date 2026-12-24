///|
test "TS printer retains typed functions, defaults, parameters and arrows" {
  let source = @source.SourceText(
    b"export function id<T extends pkg.Model = pkg.Model>(x:T = value, ...rest:T[]):T { return x; } const f = function<T>(x?:T):T { return x; }; const arrow = async <U,>({x}: Box<U>): U => x;",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let parsed = @parser.parse(source, lang=TypeScript)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  parsed.tree.validate()
  for compact in [false, true] {
    let printed = @codegen.print(parsed.tree, compact~)
    let round_trip = @parser.parse(
      source.revise(printed).unwrap(),
      lang=TypeScript,
    )
    assert_false(
      round_trip.has_errors(),
      msg="\{Repr(round_trip.diagnostics())}",
    )
    round_trip.tree.validate()
    assert_eq(round_trip.tree.node_count(), parsed.tree.node_count())
    assert_eq(@codegen.print(round_trip.tree, compact~), printed)
  }
}
