///|
test "TS printer retains structural types, predicates and receivers in both modes" {
  let source = @source.SourceText(
    b"let shape: { readonly tag?: 'x'; map<T>(x: T): T; [key: string]: number; [Symbol.iterator](): Iter; new (x: T): Box; get id(): number; set id(v: number) }; let result: readonly [first: string, rest?: number]; let f: <T>(x: T) => T; let c: abstract new (x: string) => Box; let q: typeof o.make<T>; function guard(this: Box, value: unknown): asserts value is Box {}",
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
