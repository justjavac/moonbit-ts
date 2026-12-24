///|
/// Generate successful native fields, lexical initializer frames and dense member lists.
pub fn class_field_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 1024 {
    return None
  }
  let dense = StringBuilder()
  dense.write_string("class Dense{")
  for index in 0..<64 {
    dense.write_string("field\{index}=seed+\{index};")
  }
  dense.write_string("}")
  let dense_bytes = @utf8.encode(dense.to_string())
  let output = @buffer.Buffer(capacity=groups * 4096)
  output.write_bytesview(
    b"// moonbit-ts P2-04.02 native class field corpus v1\n",
  )
  for _ in 0..<groups {
    output.write_bytesview(
      b"/* class fields */{class Fields{value;#secret=seed;static count=1;static #cache=seed;static;static=2;static static;async;get;set;accessor;[key]=value;[(left,right)]=value;'name'=2;0xff=3;1n=4;x=new.target;y=()=>new.target;parent=super.value;deferred=()=>super.value;nested=function(){return arguments;};object={m(){return arguments;}};template=`a${{v:1}.v}b`;}const expression=class{#x=1;static x=2;[key in map]=value in table;factory=()=>class{value=1;};};const made=new(class{value=1;})();const named=(class{value=2;}).name;function ordinary(a=class{value=1;x=()=>new.target;}){return class{[new.target]=super.value;};}async function asyncFrame(a=class{x=async()=>await value;}){return class{[await key]=1;value=async()=>await seed;};}function* generatorFrame(a=class{x=function*(){yield seed;};}){return class{[yield key]=1;value=function*(){yield seed;};};}const object={m(){return class{[super.key]=()=>super.value;};}};for(let C=class{[key in map]=value in table;};;){break;}class UTF8{#\xe7\xa7\x81=\xe6\xba\x90;['\xe9\x94\xae']=\xe5\x80\xbc;}",
    )
    output.write_bytesview(dense_bytes)
    output.write_bytesview(b"}\n")
  }
  Some(output.to_bytes())
}
