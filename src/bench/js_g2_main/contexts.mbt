///|
priv enum Goals {
  All
  None
  ModuleOnly
  CommonJsOnly
  SloppyOnly
}

///|
fn Goals::accepts(expected : Goals, goal : @ts.SourceType) -> Bool {
  match expected {
    All => true
    None => false
    ModuleOnly => goal == Module
    CommonJsOnly => goal == CommonJs
    SloppyOnly => goal != Module
  }
}

///|
/// Whole-program controls derived from ECMA-262 grammar parameters and early errors.
let contexts : ReadOnlyArray[(String, String, Goals)] = [
  ("object-arrow-super", "const o={m(){return () => super.x?.(1);}};", All),
  (
    "object-function-super",
    "const o={m(){return function(){return super.x;};}};",
    None,
  ),
  ("object-computed-name-no-home-object", "const o={[super.x](){}};", None),
  (
    "object-computed-key-inherits-home-object",
    "const o={m(){return {[super.x](){return super.y;}};}};",
    All,
  ),
  (
    "object-getter-arity-through-pattern",
    "const o={get x({y}){return y;}};",
    None,
  ),
  ("object-setter-pattern", "const o={set x({y: z}){this.z=z;}};", All),
  (
    "derived-constructor-arrow-super",
    "class C extends B{constructor(){(()=>super())();}}",
    All,
  ),
  (
    "derived-constructor-function-super",
    "class C extends B{constructor(){(function(){super();})();}}",
    None,
  ),
  (
    "class-method-arrow-super",
    "class C extends B{m(){return () => super.x?.(1);}}",
    All,
  ),
  (
    "class-field-arrow-super-call",
    "class C extends B{field=()=>super();}",
    None,
  ),
  ("class-field-arrow-new-target", "class C{field=()=>new.target;}", All),
  (
    "class-static-arrow-super-property",
    "class C extends B{static{let f=()=>super.x;}}",
    All,
  ),
  ("class-static-return", "class C{static{if(x)return y;}}", None),
  (
    "class-static-inner-function-return",
    "class C{static{function f(){return new.target;}}}",
    All,
  ),
  (
    "class-computed-name-outer-await",
    "async function f(){return class {[await key](){}};}",
    All,
  ),
  (
    "class-computed-name-outer-yield",
    "function* f(){return class {[yield key](){}};}",
    All,
  ),
  (
    "class-static-no-outer-await",
    "async function f(){class C{static{await value;}}}",
    None,
  ),
  (
    "class-field-no-outer-yield",
    "function* f(){return class{field=yield value;};}",
    None,
  ),
  (
    "class-field-nested-async-permission",
    "class C{field=async()=>await value;}",
    All,
  ),
  (
    "class-private-brand-with-object-method",
    "class C{#x;m(){return {m:(o)=>#x in o};}}",
    All,
  ),
  ("function-arrow-new-target", "function f(){return () => new.target;}", All),
  ("root-arrow-new-target", "const f=()=>new.target;", CommonJsOnly),
  ("root-return-template", "return `${/ok/u.test('ok')}`;", CommonJsOnly),
  (
    "template-module-meta",
    "const out=tag`${import.meta.url}${/a/.source}`;",
    ModuleOnly,
  ),
  ("function-static-import", "function f(){import x from 'm';return x;}", None),
  (
    "export-class-computed-regexp",
    "export default class extends B{[/r/u.source](){return super.x;}}",
    ModuleOnly,
  ),
  (
    "pattern-computed-template-and-regexp",
    "for(const {[tag`${/r/.source}`]: x=1} of all){if(x)debugger;}",
    All,
  ),
  (
    "pattern-parenthesized-in-in-loop",
    "for(const {x=(y in z)} of items){x;}",
    All,
  ),
  (
    "async-cover-pattern-and-regexp",
    "const f=async({x=/r/}={})=>{return (await x)?.source;};",
    All,
  ),
  ("sloppy-var-in-initializer", "for(var x=/r/ in scope){break;}", SloppyOnly),
  (
    "strict-var-in-initializer",
    "'use strict';for(var x=/r/ in scope){break;}",
    None,
  ),
  ("sloppy-if-function", "if(x)function f(){return /r/;}", SloppyOnly),
  ("class-get-newline-without-method", "class C { get\nx = 1; }", None),
  ("optional-chain-logical-assignment", "x?.y ??= /r/;", None),
  ("nested-private-super", "class C extends B{#p;m(){return super.#p;}}", None),
  ("parenthesized-array-assignment-pattern", "([x]) = values;", None),
  ("asi-regexp-after-assigned-block-arrow", "f = () => {}\n/=/g.test(y);", All),
  ("asi-regexp-after-conditional-block-arrow", "a ? b : () => {}\n/=/;", All),
  ("asi-regexp-after-sequence-block-arrow", "a, () => {}\n/=/;", All),
  ("asi-regexp-after-bare-yield", "function* g(){ a ? b : yield\n/=/; }", All),
  ("asi-regexp-explicit-semicolon", "f = () => {};\n/=/g.test(y);", All),
  ("asi-regexp-arrow-same-line", "f = () => {} /=/;", None),
  ("asi-regexp-identifier-assignment", "x\n/=2;", All),
  ("asi-regexp-identifier-has-division-goal", "x\n/=/;", None),
  ("asi-regexp-parenthesized-arrow-division", "const v = (()=>{})\n/ 2;", All),
  (
    "asi-regexp-expression-body-has-division-goal",
    "f = () => x\n/=/g.test(y);",
    None,
  ),
]
