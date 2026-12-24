///|
/// Generate real Module declarations with source-backed binding spellings.
///
/// Each block has 49 nodes: all variable kinds, comma/conditional/sequence
/// initializers, escaped and Unicode bindings, contextual names and nested
/// declaration lists. Generation precedes timing; Program adds one node.
pub fn declaration_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 1024 {
    return None
  }
  let buffer = @buffer.Buffer(capacity=groups * 256)
  buffer.write_bytesview(
    b"// moonbit-ts P2-02.02 native declaration corpus v1\n",
  )
  for _ in 0..<groups {
    buffer.write_bytesview(
      b"/* declarations */{\nvar a,b=0;\nlet c,d=(a,b);\nconst e=c?d:a,f=factory(a in obj);\nlet \\u0067=e+1;\nconst \xe4\xb8\xad=\\u0067;\n{let of=\xe4\xb8\xad;let async=of;}\n}\n",
    )
  }
  Some(buffer.to_bytes())
}
