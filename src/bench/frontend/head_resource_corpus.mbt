///|
/// Generate successful full heads, resource lists and independent async hints.
pub fn head_resource_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 1024 {
    return None
  }
  let dense = StringBuilder()
  dense.write_string("using p0=seed")
  for index in 1..<64 {
    dense.write_string(",p\{index}=seed")
  }
  dense.write_string(";")
  let dense = @utf8.encode(dense.to_string())
  let output = @buffer.Buffer(capacity=groups * 3072)
  output.write_bytesview(
    b"// moonbit-ts P2-03.06 native complete head/resource corpus v1\n",
  )
  for _ in 0..<groups {
    output.write_bytesview(
      b"/* heads */{let {value:a=seed,...extra}=src;const [b,,...rest]=xs;try{}catch({value:[c=seed,...errorRest]}){for(let [item] of xs){break;}}for(var [v]=xs;test;){break;}for(const {[key]:item} in src){}for(var {k} in src){}for([a,,...rest] of xs){}for({value:a,...object.rest} in src){}outer:for(let {[(left,right)]:item=seed} of xs){continue outer;}using first=make(src),second=init(first);for(using item=src;test;){break;}for(using of=seed;test;){break;}for(using \\u006ff of xs){}async function work({input},...args){await using asyncResource=make(input);using syncResource=src;for(using item of xs){}for(await using item of xs){}for await(using item of xs){}for await(await using item of xs){}for await(async of xs){}for await([input,...object.rest] of xs){}try{}catch({value:local}){for(let [item] of xs){return ()=>new.target;}}return asyncResource;}const handlers={async run(a=super.x){await using local=super.x;for await(using item of super.values){return ()=>super.x;}return a;},get value(){using local=super.value;return local;},*iterate(){using local=src;for(let [item=yield local] of xs){yield item;}}};using \xe5\x87\xbd=seed,\xf0\x90\x90\x80=src;",
    )
    output.write_bytesview(dense)
    output.write_bytesview(b"}\n")
  }
  Some(output.to_bytes())
}
