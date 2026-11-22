///|
test "bounded method mutations retain normalized AST diagnostics tables and ownership" {
  let sources : Array[Bytes] = [
    b"const o={async *m(a){yield await super.x;}};", b"const o={get x(){return super.x;},set x(v){super.x=v;}};",
    b"const o={m(a=()=>super.x){return {[super.x](){} };}};", b"const o={m(){async(a={m(){return super.x;}});}};",
  ]
  let replacements : Array[Byte] = [
    b'\x00', b'\xff', b'}', b'*', b'(', b'?', b'\n', b'\\',
  ]
  let mut mutations = 0
  let mut checks = 0
  let mut byte_count = 0
  for source in sources {
    byte_count += source.length()
    for index in 0..<source.length() {
      for byte in replacements {
        let bytes = source.to_array()
        bytes[index] = byte
        let bytes = Bytes::from_array(bytes)
        for source_type in [@parser.SourceType::Script, Module, CommonJs] {
          errdefer println(
            "method mutation source=\{Repr(source)} offset=\{index} byte=\{byte} goal=\{Repr(source_type)}",
          )
          checks += verify_expression_modes(bytes, source_type~)
          mutations += 1
        }
      }
    }
  }
  assert_eq(mutations, byte_count * replacements.length() * 3)
  assert_eq(checks, mutations * 8)
  println(
    "object-method-mutations bytes=\{byte_count} sources=4 mutations=\{mutations} policy-checks=\{checks}",
  )
}
