///|
/// Generate six control kinds and NoIn conditional declaration heads natively.
///
/// Each independent block contains 53 nodes; Program adds one. Keyword and
/// source-backed fields are actual parsed JS, generated before measurement.
pub fn control_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 1024 {
    return None
  }
  let buffer = @buffer.Buffer(capacity=groups * 256)
  buffer.write_bytesview(b"// moonbit-ts P2-02.03 native control corpus v1\n")
  for _ in 0..<groups {
    buffer.write_bytesview(
      b"/* controls */{if(a)b;else c;while(a)b;do b;while(a);for(let i=0;i<n;i++)x;for(var k in obj)k;for(const v of list)v;for(var t=a?b in obj:c;;)t;}\n",
    )
  }
  Some(buffer.to_bytes())
}
