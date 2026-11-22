///|
test "deterministic head and resource mutations preserve AST tables diagnostics and option boundaries" {
  let sources : Array[Bytes] = [
    b"{using x=src;for(using y of xs){break;}}", b"async function f(){await using x=src;for await(using y of xs){return y;}}",
    b"for(let {a=1} of xs){try{}catch([b,...r]){}}", b"const o={async m(){for(await using x of super.values){return x;}}};",
  ]
  let replacements : Array[Byte] = [
    b'\x00', b'\xff', b'}', b',', b'(', b'=', b'\n', b'\\',
  ]
  let mut byte_count = 0
  let mut mutations = 0
  let mut checks = 0
  for source in sources {
    byte_count += source.length()
    for index in 0..<source.length() {
      for byte in replacements {
        let bytes = source.to_array()
        bytes[index] = byte
        let bytes = Bytes::from_array(bytes)
        for source_type in [@parser.SourceType::Script, Module, CommonJs] {
          for
            resource_management in [
              @parser.ResourceManagement::Disabled,
              Tc39V1,
            ] {
            errdefer println(
              "head/resource mutation offset=\{index} byte=\{byte} goal=\{Repr(source_type)} extension=\{Repr(resource_management)} source=\{Repr(source)}",
            )
            checks += verify_expression_modes(
              bytes,
              source_type~,
              resource_management~,
            )
            mutations += 1
          }
        }
      }
    }
  }
  assert_eq(mutations, byte_count * replacements.length() * 3 * 2)
  assert_eq(checks, mutations * 8)
  println(
    "heads-resources-mutations bytes=\{byte_count} sources=4 mutations=\{mutations} policy-checks=\{checks}",
  )
}
