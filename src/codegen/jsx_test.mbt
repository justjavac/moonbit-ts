///|
test "JSX printing preserves entity spelling, child whitespace and embedded expressions" {
  let input = source(
    b"function render(value){return <><item title=\"a &amp; b\" {...props}> line &lt;\r\n<child /> {value + 1}{/* keep */}</item><svg:path/></>;}",
  )
  let parsed = @parser.parse(input, lang=Jsx)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  for compact in [false, true] {
    let output = @codegen.print(
      parsed.tree,
      compact~,
      comments=parsed.comments(),
    )
    let reparsed = @parser.parse(input.revise(output).unwrap(), lang=Jsx)
    assert_false(reparsed.has_errors(), msg="\{Repr(reparsed.diagnostics())}")
    @exprcheck.verify_round_trip(parsed, reparsed)
    assert_eq(
      @codegen.print(reparsed.tree, compact~, comments=reparsed.comments()),
      output,
    )
  }
}

///|
test "TSX printing keeps a single generic arrow unambiguous and retains tag arguments" {
  let input = source(
    b"import type {T} from 'model'; const render = <U,>(x: U) => <UI.Row<Box<T> /* keep */> item={x as U}> &amp;\r\n<End<U /* here */>>child</End></UI.Row>;",
  )
  let parsed = @parser.parse(input, lang=Tsx)
  assert_false(parsed.has_errors(), msg="\{Repr(parsed.diagnostics())}")
  for compact in [false, true] {
    let output = @codegen.print(
      parsed.tree,
      compact~,
      comments=parsed.comments(),
    )
    let again = @parser.parse(input.revise(output).unwrap(), lang=Tsx)
    assert_false(again.has_errors(), msg="\{Repr(again.diagnostics())}")
    @exprcheck.verify_round_trip(parsed, again)
    assert_eq(again.comments().length(), 2)
    assert_eq(
      @codegen.print(again.tree, compact~, comments=again.comments()),
      output,
    )
  }
}
