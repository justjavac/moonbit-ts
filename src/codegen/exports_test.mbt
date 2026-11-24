///|
fn export_print_source(text : String) -> @source.SourceText {
  @source.SourceText(
    @utf8.encode(text),
    file_id=@source.FileId::from_index(0).unwrap(),
  )
}

///|
test "export printer preserves declaration identity roles attributes and semantic fixed points" {
  let sources = [
    "const a=1;export{a};", "const a=1;export{a as 'x'};", "export{};", "export{}from'm';",
    "export{a,default as d,'x' as 'y'}from'm';", "export*from'm';", "export*as'ns'from'm';",
    "export{a}from'm'with{};", "export*from'm'with{type:'json'};", "export*as ns from'm'with{};",
    "export var a=1,b=2;", "export const {a=1,b:c}=src;", "export function f(a=1){return a;}",
    "export async function* f(){yield await x;}", "export class C extends B{m(){return super.x;}}",
    "export default function(){}", "export default async function*(){}", "export default class{}",
    "export default class extends B{}", "export default (function(){});", "export default (class{});",
    "export default(a,b);", "export default async x=>await x;", "export default async\nfunction f(){}",
    "export default\nasync function f(){}", "/*lead*/export/*clause*/{a/*as*/as/*name*/'x'}/*from*/from/*source*/'m'/*attrs*/with{/*key*/type:/*value*/'json'/*end*/};",
  ]
  let mut trips = 0
  for text in sources {
    for preserve_parens in [false, true] {
      for comments in [false, true] {
        let result = @parser.parse(
          export_print_source(text),
          lang=JavaScript,
          preserve_parens~,
          comments=if comments { Collect } else { Skip },
        )
        assert_false(result.has_errors())
        for compact in [false, true] {
          errdefer println("export print source=\{text} compact=\{compact}")
          let output = @codegen.print(
            result.tree,
            compact~,
            comments=result.comments(),
          )
          let again = @parser.parse(
            result.source().revise(output).unwrap(),
            lang=JavaScript,
            preserve_parens~,
            comments=if comments { Collect } else { Skip },
          )
          assert_false(again.has_errors())
          @exprcheck.verify_round_trip(result, again)
          assert_eq(
            @codegen.print(again.tree, compact~, comments=again.comments()),
            output,
          )
          trips += 1
        }
      }
    }
  }
  println(
    "static-export-printer sources=\{sources.length()} semantic-round-trips=\{trips} fixed-points=\{trips}",
  )
}
