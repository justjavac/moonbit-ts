///|
/// Generate Module clauses, jumps, escaped labels and isolated function frames.
///
/// Each independent block contains 60 actual nodes; Program adds one. With is
/// strict-invalid in Module and is covered separately by native Script tests.
pub fn clause_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 1024 {
    return None
  }
  let buffer = @buffer.Buffer(capacity=groups * 320)
  buffer.write_bytesview(b"// moonbit-ts P2-02.04 native clause corpus v1\n")
  for _ in 0..<groups {
    buffer.write_bytesview(
      b"/* clauses */{L:\\u004d:while(ready){if(stop)break L;continue M;}switch(value){case 0:debugger;break;default:throw error;}try{work();}catch(err){throw err;}finally{debugger;}try{work();}catch{fallback();}try{work();}finally{cleanup();}function f(arg){return arg;}}\n",
    )
  }
  Some(buffer.to_bytes())
}
