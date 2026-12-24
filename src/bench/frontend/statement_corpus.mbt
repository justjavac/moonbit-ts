///|
/// Produce real block/list/semicolon/ASI syntax before native measurement.
///
/// Each source-order group has 24 nodes including its outer block; Program
/// adds one. Expressions cross line terminators, nested blocks and a regexp
/// statement follows a completed block. This is the statement framework corpus,
/// with loops, declarations and complete statement grammar tested later.
pub fn statement_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 1024 {
    return None
  }
  let buffer = @buffer.Buffer(capacity=groups * 96)
  buffer.write_bytesview(
    b"// moonbit-ts P2-02.01 statement framework corpus v1\n",
  )
  for _ in 0..<groups {
    buffer.write_bytesview(
      b"/* statements */{\n;\n{}\n{a\nb;}\na\n++b;\n{c(d);}\n/r/.test(e);\n}\n",
    )
  }
  Some(buffer.to_bytes())
}
