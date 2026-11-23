///|
test "supported methods and unsupported extensions retain complete nested formals template and regexp ranges" {
  let members : Array[(String, Bool)] = [
    ("m(a={x:1}){return `${{v:1}.v}`;}", false),
    ("static(){if(x){f();}}", false),
    ("static{if(x){f();}}", false),
    ("get x(){return y;}", false),
    ("accessor x=1;", true),
    ("m(a={x:1}){return /[}]/g.test(a);}", false),
    ("static{const expression=/}/;}", false),
    ("m(){if(x)/}/.test(x);}", false),
    ("m(){const value=f()/divisor;return /[}]/;}", false),
  ]
  for (text, diagnosed) in members {
    let bytes = @utf8.encode("class C{\{text}z=2;}debugger;")
    let result = @parser.parse(input(bytes), lang=JavaScript, tokens=true)
    assert_eq(result.has_errors(), diagnosed, msg=text)
    result.tree.validate()
    let body = field_body(result)
    assert_eq(
      result.tree.child_count(body),
      2,
      msg="\{text} \{Repr(result.diagnostics())}",
    )
    let recovered = result.tree.child_at(body, 0)
    assert_eq(
      result.tree.kind(recovered),
      if diagnosed {
        ErrorNode
      } else if text.has_prefix("static{") {
        StaticBlock
      } else {
        MethodDefinition
      },
    )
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
