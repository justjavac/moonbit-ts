///|
/// Generate successful class headers, strict heritage and caller context crossings.
pub fn class_header_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 1024 {
    return None
  }
  let dense = StringBuilder()
  dense.write_string("class Dense extends factory(")
  for index in 0..<64 {
    if index > 0 {
      dense.write_string(",")
    }
    dense.write_string("p\{index}")
  }
  dense.write_string("){}")
  let dense_bytes = @utf8.encode(dense.to_string())
  let output = @buffer.Buffer(capacity=groups * 2048)
  output.write_bytesview(
    b"// moonbit-ts P2-04.01 native class header corpus v1\n",
  )
  for _ in 0..<groups {
    output.write_bytesview(
      b"/* class headers */{class Empty{}class Derived extends Base{}const anonymous=class{};const named=class Named extends make(Base){};const keyed=class extends Base[key]{};const nullable=class extends null{};class Conditional extends (pick?Left:Right){}class Sequence extends (sideEffect(),Base){}class Assigned extends (Base=Next){}class Membership extends (key in map){}class Unary extends (!test){}class Update extends (++value){}class Nested extends class Inner extends Base{}{}class Tagged extends tag`base${value}`{}const instance=new(class{})();const selected=(class{}).name;const call=(class{})(value);const maker=(a=class{})=>class extends Base{};function ordinary(arg=class extends new.target{}){return class extends (()=>new.target){};}async function asynchronous(){const C=class extends (await Base){};const fn=(a=class extends (async()=>await Base){})=>a;return C;}function* generator(){const C=class extends (yield Base){};return C;}const object={m(){return class extends super.Base{};}};for(let C=class extends base[key in map]{};;){break;}class \xe7\xb1\xbb extends \xe5\x9f\xba{}const escaped=class \\u0041{};",
    )
    output.write_bytesview(dense_bytes)
    output.write_bytesview(b"}\n")
  }
  Some(output.to_bytes())
}
