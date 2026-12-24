///|
/// Generate a complete Module with unique bindings/exports and one default export.
///
/// The core group is119 grammar nodes; the independently counted proposal suffix
/// adds35. The file prefix and Program add7. Source generation precedes timing.
pub fn module_mixed_corpus(groups : Int32, proposals~ : Bool = false) -> Bytes? {
  if groups < 1 || groups > 8192 {
    return None
  }
  let output = @buffer.Buffer(
    capacity=groups * (if proposals { 1600 } else { 1200 }),
  )
  output.write_bytesview(
    b"// native mixed module corpus: fixed unique names, no resolution\n",
  )
  output.write_bytesview(
    b"export default function(){return import('default');}\n",
  )
  for group in 0..<groups {
    let n = group.to_string()
    output.write_string_utf8(
      "import def\{n},{named as local\{n}} from 'm\{n}' with {type:'json'};import * as ns\{n} from 'm\{n}' with {};import 'side\{n}';\n",
    )
    output.write_string_utf8(
      "export {def\{n} as alias\{n},local\{n}};export {remote as forwarded\{n}} from 'other\{n}' with {type:'json'};export * as star\{n} from 'all\{n}' with {};export * from 'all\{n}';\n",
    )
    output.write_string_utf8(
      "export const value\{n}=import('dyn\{n}',{with:{type:'json'}});export function fn\{n}(a=()=>import(new.target)){return ()=>import.meta;}\n",
    )
    output.write_string_utf8(
      "export class Class\{n} extends Base{field=import.meta;static{import('static\{n}');}method(){return ()=>import(super.value);}}\n",
    )
    output.write_string_utf8(
      "const noIn\{n}=()=>{for(import(left in right);;){break;}return ns\{n};};async function async\{n}(a){return await import(a);}function* gen\{n}(a){yield import(a);}\n",
    )
    if proposals {
      output.write_string_utf8(
        "import source source\{n} from 'source\{n}';import defer * as deferred\{n} from 'defer\{n}' with {type:'json'};import legacy\{n} from 'legacy\{n}' assert {};\n",
      )
      output.write_string_utf8(
        "import.source('source\{n}');import.defer('defer\{n}',{with:{type:'json'}});export {source\{n} as phaseAlias\{n},deferred\{n} as deferAlias\{n}};\n",
      )
    }
  }
  Some(output.to_bytes())
}
