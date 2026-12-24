///|
test "TS printer preserves annotations in statement, export and for headers" {
  let source = @source.SourceText(
    b"export const {x}: Model.Shape=object;for(let i:number=0;i<2;i++){use(i);}for(let item:Model of items){use(item);}",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let parsed = @parser.parse(source, lang=TypeScript)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  for compact in [false, true] {
    let printed = @codegen.print(
      parsed.tree,
      comments=parsed.comments(),
      compact~,
    )
    let revisited = @parser.parse(
      source.revise(printed).unwrap(),
      lang=TypeScript,
    )
    assert_false(revisited.has_errors(), msg="\{Repr(revisited.diagnostics())}")
    revisited.tree.validate()
    assert_eq(revisited.tree.node_count(), parsed.tree.node_count())
    assert_eq(
      @codegen.print(revisited.tree, comments=revisited.comments(), compact~),
      printed,
    )
    assert_true(
      @parser.parse(source.revise(printed).unwrap(), lang=JavaScript).has_errors(),
    )
  }
}

///|
test "TS printer retains nested arguments and explicit empty angle lists" {
  let source = @source.SourceText(
    b"let a: Outer<Inner<T>> = input; let b: Box<>; let c: Box<T,>;",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let result = @parser.parse(source, lang=TypeScript)
  result.tree.validate()
  assert_false(result.has_errors(), msg="\{Repr(result.diagnostics())}")
  let printed = @codegen.print(result.tree, compact=true)
  assert_eq(printed, b"let a:Outer<Inner<T>>=input;let b:Box<>;let c:Box<T>;")
  let parsed = @parser.parse(source.revise(printed).unwrap(), lang=TypeScript)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  assert_eq(@codegen.print(parsed.tree, compact=true), printed)
}

///|
test "TS composition is a printer fixed point in both output modes" {
  let source = @source.SourceText(
    b"let a: (A | B) & C; let b: readonly (D | E)[][]; let c: & unique symbol; let d: Box<-1 | 0n | '\\u006f' | true | null>;",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let parsed = @parser.parse(source, lang=TypeScript)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  for compact in [false, true] {
    let printed = @codegen.print(parsed.tree, compact~)
    let round_trip = @parser.parse(
      source.revise(printed).unwrap(),
      lang=TypeScript,
    )
    round_trip.tree.validate()
    assert_false(
      round_trip.has_errors(),
      msg="\{Repr(round_trip.diagnostics())}",
    )
    assert_eq(round_trip.tree.node_count(), parsed.tree.node_count())
    assert_eq(@codegen.print(round_trip.tree, compact~), printed)
  }
}
