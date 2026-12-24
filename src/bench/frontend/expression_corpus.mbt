///|
/// Combine the six verified syntax families before any native measurements.
pub fn expression_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 1024 {
    return None
  }
  let families = [
    primary_corpus(1).unwrap(),
    operator_corpus(1).unwrap(),
    postfix_corpus(1).unwrap(),
    collection_corpus(1).unwrap(),
    template_corpus(1).unwrap(),
    assignment_corpus(1).unwrap(),
  ]
  let output = @buffer.Buffer(capacity=groups * 2048)
  output.write_bytesview(b"// moonbit-ts P2 ordinary expression corpus v2\n")
  for _ in 0..<groups {
    for family in families {
      output.write_bytesview(family)
    }
  }
  Some(output.to_bytes())
}
