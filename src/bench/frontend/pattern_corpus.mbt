///|
/// Generate successful binding/assignment patterns and expression islands.
pub fn pattern_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 1024 {
    return None
  }
  let buffer = @buffer.Buffer(capacity=groups * 448)
  buffer.write_bytesview(b"// moonbit-ts P2-03.01 native pattern corpus v1\n")
  for _ in 0..<groups {
    buffer.write_bytesview(
      b"/* patterns */{let {x:[a=fallback,,...rest],[key]:value,short=init,...others}=input;const [\xe4\xb8\xad=\\u0061,...\xe5\x89\xa9\xe4\xbd\x99]=\xe6\x95\xb0\xe6\x8d\xae;[target.x,{item:value=defaultValue},...tail]=source;({a=1,[key]:obj.value,...obj.rest}=source);try{work();}catch({message:msg,cause:[cause]}){use(msg,cause);}}\n",
    )
  }
  Some(buffer.to_bytes())
}
