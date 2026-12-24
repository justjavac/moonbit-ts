///|
/// Generate native static blocks, canonical private pairs and dense local tables.
pub fn class_static_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 1024 {
    return None
  }
  let dense = StringBuilder()
  dense.write_string("class Dense extends Base{")
  for index in 0..<16 {
    dense.write_string(
      "#p\{index}=seed;get #a\{index}(){return this.#p\{index};}set #a\{index}(v){this.#p\{index}=v;}static #s\{index}=seed;",
    )
  }
  dense.write_string(
    "static{this.#s0=super.value;this.f=()=>new.target;}static{for(const x of values){this.#s1=x;}}}",
  )
  let dense_bytes = @utf8.encode(dense.to_string())
  let output = @buffer.Buffer(capacity=groups * 4096)
  output.write_bytesview(
    b"// moonbit-ts P2-04.04 native static/private corpus v1\n",
  )
  for _ in 0..<groups {
    output.write_bytesview(
      b"/* static and private */{class Static extends Base{#x=seed;get #y(){return this.#x;}set #\\u0079(v){this.#x=v;}static #cache=seed;static{this.#cache=super.value;this.f=()=>super.value;this.target=new.target;}static{const value=1;this.x=value;}static{while(test){break;}outer:for(;;){break outer;}}static{switch(value){case 1:this.x=2;break;default:break;}}static{try{throw value;}catch(e){this.e=e;}finally{cleanup();}}static{this.run=async()=>await value;this.iter=function*(){yield value;};this.obj={m(){return arguments;}};}static{const D=class{#x;#y;static{this.x=1;}m(){return arguments;}};this.D=D;}static{\"use strict\";this.await=({await:1});}m(){return this.#x;}}const C=class{static{}get #x(){return 1;}set #x(v){}};function ordinary(a=class{#x;#y;static{this.x=new.target;}}){return a;}async function asyncFrame(){class C{static{this.run=async()=>await value;}}return await value;}function* generatorFrame(){class C{static{this.iter=function*(){yield value;};}}yield value;}class UTF8{#\xe7\xa7\x81=seed;get #\xe5\x90\x8d(){return this.#\xe7\xa7\x81;}set #\\u540d(\xe5\x80\xbc){this.#\xe7\xa7\x81=\xe5\x80\xbc;}static{this.x=1;}}",
    )
    output.write_bytesview(dense_bytes)
    output.write_bytesview(b"}\n")
  }
  Some(output.to_bytes())
}
