///|
test "bounded deterministic malformed-source fuzz keeps valid recovery storage" {
  let alphabet = b"abc0123=+-*/(),;{}'\" \r\n#\\\x80\xff"
  let bytes = FixedArray::make(48, b'\x00')
  let mut state = 0x1255eedaU
  for _ in 0..<512 {
    for i in 0..<bytes.length() {
      state = state * 1664525U + 1013904223U
      bytes[i] = alphabet[(state >> 16).reinterpret_as_int() % alphabet.length()]
    }
    let result = @parser.parse(
      input(Bytes::from_array(bytes[:])),
      lang=JavaScript,
      max_work=2000,
      max_nodes=512,
      max_depth=32,
    )
    result.tree.validate()
    assert_false(
      result.diagnostics().any(diagnostic => diagnostic.code == InvalidAst),
    )
    for diagnostic in result.diagnostics() {
      assert_true(result.source().slice(diagnostic.span) is Some(_))
    }
  }
}

///|
test "deep nesting produces work-budget diagnostics without stack overflow" {
  let bytes : Array[Byte] = []
  for _ in 0..<256 {
    bytes.push(b'(')
  }
  bytes.push(b'1')
  for _ in 0..<256 {
    bytes.push(b')')
  }
  bytes.push(b';')
  let result = @parser.parse(
    input(Bytes::from_array(bytes[:])),
    lang=JavaScript,
    max_depth=64,
  )
  assert_true(
    result
    .diagnostics()
    .any(diagnostic => diagnostic.code == WorkBudgetExceeded),
  )
  assert_eq(result.tree.node_count(), 1)
  result.tree.validate()
}
