///|
/// Generate successful ordinary functions, complex parameters and dense headers.
pub fn function_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 1024 {
    return None
  }
  let dense = StringBuilder()
  dense.write_string("function many(")
  for index in 0..<64 {
    if index > 0 {
      dense.write_string(",")
    }
    dense.write_string("p\{index}")
  }
  dense.write_string("){return ")
  for index in 0..<64 {
    if index > 0 {
      dense.write_string("+")
    }
    dense.write_string("p\{index}")
  }
  dense.write_string(";}")
  let dense_bytes = @utf8.encode(dense.to_string())
  let buffer = @buffer.Buffer(capacity=groups * 1536)
  buffer.write_bytesview(b"// moonbit-ts P2-03.02 native function corpus v1\n")
  for _ in 0..<groups {
    buffer.write_bytesview(
      b"/* functions */{function ordinary(a,b){'use strict';return a+b;}const anonymous=function(a=new.target,{x:[b=seed,,...tail],[key]:value},...rest){return value;};const named=function self([first],other=1){return self(first,other);};const nested=function(a=function inner(b=new.target){return b;}){return a();};const \\u0066=function(\xf0\x90\x90\x80=\xe5\x87\xbd,...\xe4\xbd\x99){return \xf0\x90\x90\x80;};const immediate=function(){return 1;}();const instance=new function C({value}={}){return value;}(input);const restPattern=function(...[head=seed,...tail]){return tail;};",
    )
    buffer.write_bytesview(dense_bytes)
    buffer.write_bytesview(b"}\n")
  }
  Some(buffer.to_bytes())
}
