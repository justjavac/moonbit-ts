///|
/// Build nested raw/tagged templates with real arrays/objects/callers before timing.
pub fn template_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 4096 {
    return None
  }
  let output = @buffer.Buffer(capacity=groups * 512)
  output.write_bytesview(b"// moonbit-ts P2 template corpus v1\n")
  for _ in 0..<groups {
    output.write_bytesview(
      b"/*group*/{const t=`plain\\uD800\xe4\xb8\xad${a+b}tail${({x:[y,,]}).x[0]}`;",
    )
    output.write_bytesview(
      b"tag`\\x${`inner${f(a)}`}end`;factory()`head${/x/.test(s)}tail`(a);",
    )
    output.write_bytesview(b"new tag`n${a}`(b);(root?.tag)`g${a}`;}\n")
  }
  Some(output.to_bytes())
}
