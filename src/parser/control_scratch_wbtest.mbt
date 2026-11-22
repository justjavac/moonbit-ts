///|
test "control grammar restores statement expression scratch and all depth frames" {
  for
    bytes in [
      b"if(a)for(var x=f(a in b);x;x--)while(x){c;}", b"do{for(const x of y)if(x)c;else d;}while(a);",
      b"for(var x=a?b in c:d;;)if(a)b;else c;", b"if(a)else b;", b"for(var x,y in z);",
    ] {
    let context = statement_context(bytes)
    let scratch = context.scratch[:].to_owned()
    let quasis = context.quasi_scratch[:].to_owned()
    ignore(context.statement())
    assert_eq(context.current.kind, Eof)
    assert_eq(context.scratch, scratch)
    assert_eq(context.quasi_scratch, quasis)
    assert_eq(context.depth, 0)
    assert_eq(context.functions, 0)
  }
}

///|
test "for declaration metadata uses only the existing Parsed facts word" {
  let cases : Array[(Bytes, UInt32)] = [
    (
      b"var x=0,y in obj",
      FACT_DECLARATION |
      FACT_DECL_VAR |
      FACT_DECL_SIMPLE |
      FACT_DECL_INITIALIZED |
      FACT_DECL_MULTIPLE,
    ),
    (
      b"const x;",
      FACT_DECLARATION |
      FACT_DECL_CONST |
      FACT_DECL_SIMPLE |
      FACT_DECL_MISSING_INITIALIZER,
    ),
    (b"let x of obj", FACT_DECLARATION | FACT_DECL_SIMPLE),
  ]
  for (bytes, expected) in cases {
    let context = statement_context(bytes)
    let head = context.variables(for_head=true)
    assert_eq(head.facts, expected)
    assert_true(context.diagnostics.is_empty())
  }
}
