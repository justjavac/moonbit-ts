///|
/// Generate valid member/call/new/chain/import syntax before native timing.
pub fn postfix_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 4096 {
    return None
  }
  let output = @buffer.Buffer(capacity=groups * 512)
  output.write_bytesview(b"// moonbit-ts P2 postfix corpus v1\n")
  for _ in 0..<groups {
    output.write_bytesview(
      b"/*group*/{obj.field[key](value,...args).next;obj.\\u0069f(value);",
    )
    output.write_bytesview(
      b"root?.node[key]?.(value,...args).tail;(root?.node).tail++;",
    )
    output.write_bytesview(
      b"new Ctor(value,...args).method(key);new (factory().Ctor)(value);",
    )
    output.write_bytesview(b"new (root?.Ctor)(value);new Ctor;new new Ctor();")
    output.write_bytesview(b"import('pkg',opts).then(handle);import.meta.url;")
    output.write_bytesview(b"function probe(){return new.target;}}\n")
  }
  Some(output.to_bytes())
}
