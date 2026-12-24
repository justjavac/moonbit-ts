///|
/// Combine all six verified function-stage families in isolated Module bundles.
pub fn function_all_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 1024 {
    return None
  }
  let families = [
    pattern_corpus(1).unwrap(),
    function_corpus(1).unwrap(),
    arrow_corpus(1).unwrap(),
    suspension_corpus(1).unwrap(),
    object_method_corpus(1).unwrap(),
    head_resource_corpus(1).unwrap(),
  ]
  let buffer = @buffer.Buffer(capacity=groups * 10240)
  buffer.write_bytesview(
    b"// moonbit-ts P2-03.07 combined native Module function-stage corpus v1\n",
  )
  for _ in 0..<groups {
    buffer.write_bytesview(b"{\n")
    for family in families {
      buffer.write_bytesview(b"{\n")
      buffer.write_bytesview(family)
      buffer.write_bytesview(b"}\n")
    }
    buffer.write_bytesview(b"}\n")
  }
  Some(buffer.to_bytes())
}
