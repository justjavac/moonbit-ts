///|
/// Generate successful Module grammar with unique bindings and every static import family.
///
/// Sources, specifiers, attributes, raw/cooked Unicode and empty-clause presence
/// are constructed before timing. Nested functions/classes additionally exercise
/// dynamic import and import.meta. This corpus never resolves or executes modules.
pub fn import_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 4096 {
    return None
  }
  let output = @buffer.Buffer(capacity=groups * 1600)
  output.write_bytesview(b"// moonbit-ts native imports corpus v1\n")
  for group in 0..<groups {
    output.write_string_utf8(
      "/*group*/import 'side-\{group}';\n" +
      "import d\{group} from 'default-\{group}';\n" +
      "import * as ns\{group} from 'namespace-\{group}';\n" +
      "import d2\{group},* as ns2\{group} from 'mixed-\{group}';\n" +
      "import {a as a\{group},default as def\{group},'x-y' as quoted\{group},as as as\{group}} from 'named-\{group}';\n" +
      "import d3\{group},{c as c\{group},source as source\{group},defer as defer\{group}} from 'combined-\{group}';\n" +
      "import {} from 'empty-\{group}';\n" +
      "import 'empty-attrs-\{group}' with {};\n" +
      "import data\{group} from 'json-\{group}' with {type:'json'};\n" +
      "import {value as val\{group}} from 'attrs-\{group}' with {'type':'json',mode:'strict'};\n" +
      "import {'𝒜' as unicode\{group}} from 'λ-\{group}' with {'t\\u0079pe':'json',𝒜:'\\uD800'};\n" +
      "import 'surrogate-\\uD800-\{group}';\n" +
      "import {from as from\{group},as as another\{group}} from 'names-\{group}';\n" +
      "import {\\u0061 as escaped\{group}} from 'escaped-\{group}';\n" +
      "const out\{group}=d\{group}+a\{group};\n" +
      "function f\{group}(){return import('dynamic-\{group}');}\n" +
      "class C\{group} extends B{m(){return import.meta;}static{const x=import('inner-\{group}');}}\n",
    )
  }
  Some(output.to_bytes())
}
