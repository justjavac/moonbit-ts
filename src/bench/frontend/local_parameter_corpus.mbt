///|
/// Generate valid sloppy ordinary-function forms with canonical duplicates.
pub fn local_parameter_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 1024 {
    return None
  }
  let buffer = @buffer.Buffer(capacity=groups * 1600)
  buffer.write_bytesview(b"// moonbit-ts P2-07.01 local parameter corpus v1\n")
  for _ in 0..<groups {
    buffer.write_bytesview(
      b"/* local parameters */{function f(a,\\u0061){return a;}async function af(a,\\u0061){return await a;}function* gf(a,\\u0061){yield a;}async function* ag(a,\\u0061){yield await a;}const fe=function inner(x,\\u0078){return x;};const ae=async function inner(x,\\u0078){return await x;};const ge=function* inner(x,\\u0078){yield x;};const age=async function* inner(x,\\u0078){yield await x;};",
    )
    buffer.write_bytesview(
      @utf8.encode(
        "const u=async function* 函(𐐀,\\u{10400}){yield await 𐐀;};",
      ),
    )
    buffer.write_bytesview(
      b"function strict(a,b){'use strict';return a+b;}function defaults(a=1,b=2){return a+b;}const methods={m(a,b){return a+b;},*g(a,b){yield a+b;},async f(a,b){return await a+b;}};const arrow=(a,b)=>a+b;const aa=async(a,b)=>await a+b;async function* dense(p0",
    )
    for index in 1..<63 {
      buffer.write_bytesview(@utf8.encode(",p\{index}"))
    }
    buffer.write_bytesview(b",\\u0070\\u0030){yield await p0;}}\n")
  }
  Some(buffer.to_bytes())
}
