///|
test "whole type imports and exports preserve line endings and contextual value names" {
  let source = strip_input(
    b"import type Default from 'types';\r\nimport type * as Types from 'types';\r\nimport type {} from 'types';\r\nexport type { Default as Alias };\r\nexport type * from 'types';\r\nexport type * as Everything from 'types';\r\nimport type from 'live';",
  )
  let result = @ts.strip_types(source, lang=TypeScript)
  assert_eq(
    result.diagnostics().length(),
    0,
    msg="\{Repr(result.diagnostics())}",
  )
  let output = result.output.unwrap()
  assert_eq(
    output, b"                                 \r\n                                    \r\n                            \r\n                                 \r\n                           \r\n                                         \r\nimport type from 'live';",
  )
  assert_eq(result.source_type, @ts.SourceType::Module)
}

///|
test "mixed module clauses erase adjacent separators without changing value requests" {
  let source = strip_input(
    b"import Factory, { type A, keep, type B as C, other, type D, } from 'pkg' with { mode: 'eager' }; export { type Shape, run, type Info as Meta, value, type End, } from 'pkg';",
  )
  let result = @ts.strip_types(source, lang=TypeScript)
  assert_eq(
    result.diagnostics().length(),
    0,
    msg="\{Repr(result.diagnostics())}",
  )
  assert_eq(
    result.output.unwrap(),
    b"import Factory, {         keep             , other        , } from 'pkg' with { mode: 'eager' }; export {             run                   , value          , } from 'pkg';",
  )
}

///|
test "ordinary module requests remain after their last named type specifier erases" {
  let source = strip_input(
    b"import { type A, type B, } from 'effect'; export { type X } from 'reexport'; import 'ordinary'; export {};",
  )
  let result = @ts.strip_types(source, lang=TypeScript)
  assert_eq(
    result.diagnostics().length(),
    0,
    msg="\{Repr(result.diagnostics())}",
  )
  let output = result.output.unwrap()
  assert_eq(
    output, b"import {                 } from 'effect'; export {        } from 'reexport'; import 'ordinary'; export {};",
  )
  assert_eq(
    @ts.strip_types(strip_input(output), lang=JavaScript).output.unwrap(),
    output,
  )
}

///|
test "namespace with only an explicit type export erases recursively" {
  let source = strip_input(
    b"namespace N { interface Shape {} export type { Shape }; } const result: N.Shape = {};",
  )
  let result = @ts.strip_types(source, lang=TypeScript)
  assert_eq(
    result.diagnostics().length(),
    0,
    msg="\{Repr(result.diagnostics())}",
  )
  let output = result.output.unwrap()
  let parsed = @ts.parse(strip_input(output), lang=JavaScript)
  assert_false(parsed.has_errors())
  assert_eq(parsed.tree.child_count(parsed.tree.root()), 1)
}
