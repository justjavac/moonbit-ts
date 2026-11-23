///|
/// Combine complete class families with isolated bindings and newline-prefix comments.
pub fn class_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 1024 {
    return None
  }
  let families = [
    class_header_corpus(1).unwrap(),
    class_field_corpus(1).unwrap(),
    class_method_corpus(1).unwrap(),
    class_static_corpus(1).unwrap(),
  ]
  let output = @buffer.Buffer(capacity=groups * 10240)
  output.write_bytes(
    b"// moonbit-ts P2-04.05 combined native Module class corpus v1\n",
  )
  for _ in 0..<groups {
    output.write_bytes(b"{\n")
    for family in families {
      output.write_bytes(b"{\n")
      output.write_bytes(family)
      output.write_bytes(b"}\n")
    }
    output.write_bytes(
      b"class Prefix{static/*\n*/async m(){return await value;}}\n}\n",
    )
  }
  Some(output.to_bytes())
}
