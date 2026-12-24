///|
/// Generate successful object methods, accessors, lexical super and dense headers.
pub fn object_method_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 1024 {
    return None
  }
  let dense = StringBuilder()
  dense.write_string("async *dense(")
  for index in 0..<64 {
    if index > 0 {
      dense.write_string(",")
    }
    dense.write_string("p\{index}")
  }
  dense.write_string("){yield await(super.value+")
  for index in 0..<64 {
    if index > 0 {
      dense.write_string("+")
    }
    dense.write_string("p\{index}")
  }
  dense.write_string(");yield* super.values;return await p1;}")
  let dense_bytes = @utf8.encode(dense.to_string())
  let output = @buffer.Buffer(capacity=groups * 3072)
  output.write_bytesview(
    b"// moonbit-ts P2-03.05 native object method corpus v1\n",
  )
  for _ in 0..<groups {
    output.write_bytesview(
      b"/* methods */{const object={m(a=seed,[b,,c=1],{[key]:value},...rest){const lexical=(p=super.x)=>super.x;function plain(x=new.target){return x;}super.x=a;super[key]++;const fallback=async(a={m(){return super.x;}});return [a,b,c,value,rest,lexical,plain,fallback];},get value(){return super.value;},set value(v=seed){super.value=v;},async af(x){return await super.af(x);},*gf(x){yield;yield super.x;yield* super.values;return super[x];},async *ag(x){yield await super.next(x);yield* await super.values;},async(){return super.async;},get(){return super.get;},set(){return super.set;},async get(){return await super.get();},*set(){yield super.set;},[k in keys](x){return super[k](x);},[(left,right)](){return new super.Factory();},'str'(){return super.m?.();},1(){return super[key]?.();},1n(){return new super[key]();},__proto__(){return super.x;},get __proto__(){return super.x;},__proto__:null,async *\xe5\x87\xbd(\xf0\x90\x90\x80=seed,...\xe4\xbd\x99){yield await super.\xe5\x80\xbc(\xf0\x90\x90\x80);yield* \xe4\xbd\x99;},",
    )
    output.write_bytesview(dense_bytes)
    output.write_bytesview(
      b"};const call=object.m(seed);const holder={m(a={get x(){return super.x;},async y(){return await super.y;}}){return ()=>super.x;},...object};async function keyContext(){return {[await key](){return super.x;}};}function* keyContextGen(){return {[yield key](){return super.x;}};}}\n",
    )
  }
  Some(output.to_bytes())
}
