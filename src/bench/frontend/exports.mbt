///|
/// Generate complete successful static exports with unique exported names before timing.
///
/// One default declaration precedes every group. Groups cover local/declaration,
/// star/namespace, named/string reexport, attributes, patterns and full class/
/// function frames. Sources are syntax inputs; no module linking is performed.
pub fn export_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 4096 {
    return None
  }
  let output = @buffer.Buffer(capacity=groups * 1600)
  output.write_bytesview(
    b"// moonbit-ts native exports corpus v1\nexport default async function* main(a=1){yield await a;}\n",
  )
  for group in 0..<groups {
    output.write_string_utf8(
      "/*group*/export var var\{group}=1;\n" +
      "export let let\{group};\n" +
      "export const {a:alias\{group}=1,...rest\{group}}=src\{group};\n" +
      "export function f\{group}(a=1,...rest){return a;}\n" +
      "export function* g\{group}(){yield 1;}\n" +
      "export async function af\{group}(){return await value;}\n" +
      "export async function* ag\{group}(){yield await value;}\n" +
      "export class C\{group} extends B{#x=1;m(){return this.#x;}static{debugger;}}\n" +
      "const local\{group}=1,other\{group}=2;export {local\{group},other\{group} as out\{group}};\n" +
      "export {};\n" +
      "export {a as a\{group},default as def\{group},'x-y' as 'quoted-\{group}',class as klass\{group}} from 'named-\{group}' with {type:'json',mode:'strict'};\n" +
      "export {} from 'empty-\{group}';\n" +
      "export {} from 'empty-attrs-\{group}' with {};\n" +
      "export {𝒜 as unicode\{group}} from 'λ-\{group}' with {'t\\u0079pe':'json',𝒜:'\\uD800'};\n" +
      "export * from 'star-\{group}';\n" +
      "export * from 'attrs-\{group}' with {type:'json'};\n" +
      "export * as ns\{group} from 'namespace-\{group}' with {};\n" +
      "export * as 'string-\{group}' from 'surrogate-\\uD800-\{group}' with {'mode':'strict'};\n" +
      "export {'\\uD83D\\uDE00' as emoji\{group}} from 'emoji-\{group}';\n",
    )
  }
  Some(output.to_bytes())
}
