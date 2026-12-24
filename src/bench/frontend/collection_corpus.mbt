///|
/// Generate actual arrays/objects, escaped keys, imports and elisions outside timing.
pub fn collection_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 4096 {
    return None
  }
  let output = @buffer.Buffer(capacity=groups * 512)
  output.write_bytesview(b"// moonbit-ts P2 collection corpus v1\n")
  for _ in 0..<groups {
    output.write_bytesview(
      b"/*group*/{const items=[a,,...b,[c],{x:1,y,[k]:v,...rest}];",
    )
    output.write_bytesview(
      b"use(items,{default:true,'raw\\uD800':null,2:value,3n:other,...tail});",
    )
    output.write_bytesview(
      b"items?.[0].x;({a:[,,],b:{c:2}}).a;import('pkg',{with:{type:'json'}});",
    )
    output.write_bytesview(b"({'__pro\\u0074o__':null,\xe4\xb8\xad:value});}\n")
  }
  Some(output.to_bytes())
}
