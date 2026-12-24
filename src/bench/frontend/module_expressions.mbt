///|
/// Generate valid complete Module syntax for Yuku source / TC39 defer / legacy assert.
///
/// Three unique prefix bindings exercise ordinary defer and ambiguous source
/// names. Each group combines nine import calls, static phases, both attribute
/// syntaxes, import.meta, function/arrow, class field/static block and +In islands.
/// Generation happens before timing; input modules are never loaded or executed.
pub fn module_expression_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 8192 {
    return None
  }
  let buffer = @buffer.Buffer(capacity=groups * 768)
  buffer.write_bytesview(
    b"// native module expressions v1: source=yuku-v1 defer=tc39-v1 assert=legacy-2021\n",
  )
  buffer.write_bytesview(
    b"import defer from 'ordinary';import source from from 'phase';import source source from 'phase2';\n",
  )
  for group in 0..<groups {
    let n = group.to_string()
    buffer.write_string_utf8(
      "import source data\{n} from 's\{n}';import defer * as ns\{n} from 'd\{n}' with {type:'json'};import value\{n} from 'j\{n}' assert {type:'json'};export {data\{n} as alias\{n}};\n",
    )
    buffer.write_string_utf8(
      "import('e\{n}',{with:{type:'json'}});import.source('s\{n}');import.source('o\{n}',{with:{type:'json'}});import.defer('d\{n}',{with:{type:'json'}});import.meta;\n",
    )
    buffer.write_string_utf8(
      "function f\{n}(a=import.source('p\{n}')){return ()=>import.defer(a);}class C\{n}{field=import.source(new.target);static{import.defer('b\{n}');}}for(let x\{n}=import.source(left in right);;){break;}\n",
    )
  }
  Some(buffer.to_bytes())
}
