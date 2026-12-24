///|
/// Generate successful async/generator functions, suspension operators and fallback calls.
pub fn suspension_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 1024 {
    return None
  }
  let dense = StringBuilder()
  dense.write_string("async function* dense(")
  for index in 0..<64 {
    if index > 0 {
      dense.write_string(",")
    }
    dense.write_string("p\{index}")
  }
  dense.write_string("){yield await(")
  for index in 0..<64 {
    if index > 0 {
      dense.write_string("+")
    }
    dense.write_string("p\{index}")
  }
  dense.write_string(");yield* p0;return await p1;}")
  let dense_bytes = @utf8.encode(dense.to_string())
  let buffer = @buffer.Buffer(capacity=groups * 2048)
  buffer.write_bytesview(
    b"// moonbit-ts P2-03.04 native async generator corpus v1\n",
  )
  for _ in 0..<groups {
    buffer.write_bytesview(
      b"/* suspension */{async function af(a=seed,[b,,c=1],{[key]:value},...rest){const arrow=async x=>await x;const call=async(a=await b);return await arrow(value)+await call;}function* gf(a=seed,[b,,c=1],{[key]:value},...rest){yield;yield a;yield* values;yield (a=b=>b);const fallback=async(a=(yield b));return (yield value);}async function* ag(a=seed,[b,,c=1],{[key]:value},...rest){yield await a;yield* await values;return await(yield value);}const ae=async function named(x){return await x;};const ge=function* namedGen(x){yield x;yield* values;};const age=async function* namedAsyncGen(x){yield await x;};const arrow=async(x=1,...rest)=>await x;const lexical=function*(x=new.target){const a=(p=async()=>await x)=>new.target;yield a;};const raw=async function* \xe5\x87\xbd(\xf0\x90\x90\x80,...\xe4\xbd\x99){yield await \xf0\x90\x90\x80;yield* \xe4\xbd\x99;};function* grouping(){const v=(yield a)**2;(yield v)(1);new(yield v)();for(let a=(yield x in y);;){break;}}async function groupingAwait(){const v=(await a)**2;(await v)(1);new(await v)();for(let a=await (x in y);;){break;}}const top=await input;",
    )
    buffer.write_bytesview(dense_bytes)
    buffer.write_bytesview(b"}\n")
  }
  Some(buffer.to_bytes())
}
