///|
test "unsupported class members retain the complete source range through nested formals templates and regexp" {
  let members : Array[String] = [
    "m(a={x:1}){return `${{v:1}.v}`;}", "static(){if(x){f();}}", "static{if(x){f();}}",
    "get x(){return y;}", "accessor x=1;", "m(a={x:1}){return /[}]/g.test(a);}",
    "static{const expression=/}/;}", "m(){if(x)/}/.test(x);}", "m(){const value=f()/divisor;return /[}]/;}",
  ]
  for text in members {
    let bytes = @utf8.encode("class C{\{text}z=2;}debugger;")
    let result = @parser.parse(input(bytes), lang=JavaScript, tokens=true)
    assert_true(result.has_errors())
    result.tree.validate()
    let body = field_body(result)
    assert_eq(
      result.tree.child_count(body),
      2,
      msg="\{text} \{Repr(result.diagnostics())}",
    )
    let recovered = result.tree.child_at(body, 0)
    assert_eq(result.tree.kind(recovered), ErrorNode)
    assert_eq(
      result.source().slice(result.tree.span(recovered)).unwrap(),
      @utf8.encode(text)[:],
      msg=text,
    )
    let anchor = result.tree.child_at(body, 1)
    assert_true(
      result.tree.data(anchor) is PropertyDefinition(_, Some(_), false, false),
    )
    assert_eq(result.source().slice(result.tree.span(anchor)).unwrap(), b"z=2;")
  }
}
