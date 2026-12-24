///|
/// Combine the five verified statement families in isolated Script bundles.
pub fn statement_all_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 1024 {
    return None
  }
  let families = [
    statement_corpus(1).unwrap(),
    declaration_corpus(1).unwrap(),
    control_corpus(1).unwrap(),
    clause_corpus(1).unwrap(),
    directive_corpus(1).unwrap(),
  ]
  let buffer = @buffer.Buffer(capacity=groups * 1600)
  buffer.write_bytesview(
    b"// moonbit-ts P2-02.06 combined native Script statements v1\n",
  )
  for _ in 0..<groups {
    buffer.write_bytesview(b"{\n")
    for family in families {
      buffer.write_bytesview(family)
    }
    buffer.write_bytesview(b"}\n")
  }
  Some(buffer.to_bytes())
}
