///|
/// Generate source-backed ordinary-primary syntax outside the measured interval.
///
/// Each isolated block contributes 33 nodes; the Program adds one root.
pub fn primary_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 16384 {
    return None
  }
  let output = @buffer.Buffer(capacity=groups * 160)
  output.write_bytesview(b"// moonbit-ts P2 ordinary primary corpus v1\n")
  for _ in 0..<groups {
    output.write_bytesview(
      b"/*group*/{const b=true;const n=0xF_Fn;const s='\\uD800';const r=/[\\/\xe4\xb8\xad]/dgimsy;this;null;false;b / /x/u;f(n,s,r);}\n",
    )
  }
  Some(output.to_bytes())
}
