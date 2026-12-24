///|
/// Generate successful ordinary/async arrows and genuine non-arrow cover fallbacks.
pub fn arrow_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 1024 {
    return None
  }
  let dense = StringBuilder()
  dense.write_string("const many=(")
  for index in 0..<64 {
    if index > 0 {
      dense.write_string(",")
    }
    dense.write_string("p\{index}")
  }
  dense.write_string(")=>")
  for index in 0..<64 {
    if index > 0 {
      dense.write_string("+")
    }
    dense.write_string("p\{index}")
  }
  dense.write_string(";")
  let dense_bytes = @utf8.encode(dense.to_string())
  let buffer = @buffer.Buffer(capacity=groups * 1536)
  buffer.write_bytesview(b"// moonbit-ts P2-03.03 native arrow corpus v1\n")
  for _ in 0..<groups {
    buffer.write_bytesview(
      b"/* arrows */{const id=x=>x;const empty=()=>{};const object=()=>({x:1});const curry=a=>b=>a+b;const formal=([a,,b=seed],{x:[c],[key]:value},...rest)=>{return value;};const init=(a=b in c,f=x=>x)=>f(a);const asyncHead=async(x=1,...rest)=>{return x;};const strict=a=>{'use strict';return a;};const lexical=function(a=new.target){return (b=a)=>()=>new.target;};const restPattern=(...[head=seed,...tail])=>tail;const immediate=(x=>x)(1);const assigned=(a=({x:1}).x)=>a;const fallback=async({x:[a,,],[key]:value},...items);const grouped=(a=(b=(c=seed)));const raw=(\xf0\x90\x90\x80=\xe5\x87\xbd,...\xe4\xbd\x99)=>\xf0\x90\x90\x80;for(let f=(a=b in c)=>a;;)break;",
    )
    buffer.write_bytesview(dense_bytes)
    buffer.write_bytesview(b"}\n")
  }
  Some(buffer.to_bytes())
}
