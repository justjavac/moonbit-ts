// Learn more about moon.mod configuration:
// https://docs.moonbitlang.com/en/latest/toolchain/moon/module.html
//
// To add a dependency, run this command in your terminal:
//   moon add moonbitlang/x
//
// Or manually declare it in `import`, for example:
// import {
//   "moonbitlang/x@0.4.6",
// }

name = "justjavac/ts"

version = "0.1.0"

readme = "README.mbt.md"

repository = ""

license = "MIT"

keywords = [ "typescript", "javascript", "parser", "native" ]

preferred_target = "native"

source = "src"

description = "Native JavaScript and TypeScript compiler tooling written in MoonBit."

import {
  "moonbitlang/async@0.22.4",
}
