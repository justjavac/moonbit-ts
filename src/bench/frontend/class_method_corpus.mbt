///|
/// Generate successful native methods, constructors and caller-key contexts.
pub fn class_method_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 1024 {
    return None
  }
  let dense = StringBuilder()
  dense.write_string("class Dense{")
  for index in 0..<32 {
    dense.write_string("m\{index}(x=seed+\{index}){return x;}")
  }
  dense.write_string("}")
  let dense_bytes = @utf8.encode(dense.to_string())
  let output = @buffer.Buffer(capacity=groups * 4096)
  output.write_bytesview(
    b"// moonbit-ts P2-04.03 native class method corpus v1\n",
  )
  for _ in 0..<groups {
    output.write_bytesview(
      b"/* class methods */{class Methods extends Base{#secret=seed;static #cache=seed;constructor(value=()=>super.value){super(value());this.x=value;}m({x}=source,...rest){return [x,rest,super.value,new.target,()=>super.value,arguments];}static n(a=1){return super.value+a;}get value(){return this.#secret;}set value(v=seed){this.#secret=v;}get #p(){return this.#secret;}set #p(v){this.#secret=v;}async run(a=()=>new.target){return await a();}*iterate(a=seed){yield a;yield* values;}async *all(){yield await value;for await(const x of values){yield x;}}#private(a){return this.#secret+a;}static async #load(){return await seed;}[key](x){return x;}static [(left,right)](x){return super.value;}'name'(){return 1;}1(){return 2;}1n(){return 3;}static constructor(){return new.target;}}const C=class{constructor(){}m(){return ()=>new.target;}};const made=new(class{m(){return 1;}})();const named=(class{m(){return 2;}}).name;function ordinary(a=class{m(){return new.target;}}){return class{[new.target](){return super.value;}};}async function asyncFrame(a=class{async m(){return await seed;}}){return class{[await key](){return arguments;}};}function* generatorFrame(a=class{*m(){yield seed;}}){return class{[yield key](){return super.value;}};}const object={m(){return class{[super.key](){return ()=>super.value;}};}};for(let C=class{[key in map](){return value in table;}};;){break;}class Escape{st\\u0061tic\nm(){}g\\u0065t\nn(){}s\\u0065t\nx=1;}class UTF8{#\xe7\xa7\x81(){return \xe6\xba\x90;}['\xe9\x94\xae'](\xe5\x80\xbc){return \xe5\x80\xbc;}}",
    )
    output.write_bytesview(dense_bytes)
    output.write_bytesview(b"}\n")
  }
  Some(output.to_bytes())
}
