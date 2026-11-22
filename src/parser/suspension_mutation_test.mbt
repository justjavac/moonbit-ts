///|
test "bounded suspension byte mutations keep normalized fields diagnostics and ownership" {
  let sources : Array[Bytes] = [
    b"async function* f(a){yield await a;yield* values;}", b"function* f(){async(a=(yield 1));yield a;}",
    b"async function f(){const g=(a=await x)=>a;}", b"const f=async(a=1)=>await a;",
  ]
  let replacements : Array[Byte] = [
    b'\x00', b'\xff', b';', b'*', b'(', b'=', b'\n', b'\\',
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
            "mutation source=\{Repr(source)} offset=\{index} byte=\{byte} goal=\{Repr(source_type)}",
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
    "suspension-mutations bytes=\{byte_count} sources=4 mutations=\{mutations} policy-checks=\{checks}",
  )
}
