///|
fn check_push_children_tree(tree : @ast.Tree) -> Unit raise {
  for index in 0..<tree.node_count() {
    let id = @ast.NodeId::from_index(index).unwrap()
    let data = tree.data(id)
    let expected_count = tree.child_count_data(id, data)
    let got : Array[@ast.NodeId] = []
    push_children(tree, id, data, got)
    assert_eq(got.length(), expected_count)
    for i in 0..<expected_count {
      assert_eq(got[i], tree.child_at_data(id, data, i))
    }
  }
}

///|
fn rich_sources() -> Array[String] {
  [
    "const x: number = 1; let y: string | undefined; type A<T extends Record<string, unknown> = {}> = T[] | null;",
    "interface Foo<T> extends Bar<T>, Baz { readonly x?: number; [k: string]: unknown; new <U>(a: U): Foo<T>; get a(): string; }",
    "export default function foo<T extends object>(a?: T, b = 1, ...rest: string[]): asserts a is T { if (a) return; throw a; }",
    "export function f(a: number): number; export function f(a: string): string; export function f(a: unknown) { return a; }",
    "class C<T = never> extends Base<T> implements I<T>, J { #priv: T; static readonly s!: number; accessor a = 1; constructor(private x: T, public y?: number) { super(x); } async m<U>(this: C<T>, x?: U): Promise<U | void> { await x; } get g() { return 1; } set g(v: number) {} }",
    "declare global { interface Window { foo: string } var g: number; function gf(): void; } declare module 'x' { export = y; }",
    "import type { A, B as C } from 'm' with { type: 'json' }; import x, { type Y, z } from 'n' assert { type: 'json' }; export type { A as D }; export * as ns from 'm'; export = foo; import q = require('q');",
    "const v = a?.b?.[c]?.<T>(x)! as const satisfies T as unknown as string; type Q<T> = T extends (infer U extends string) ? U : never; type K = keyof typeof obj & `a${string}b`;",
    "const fn = <T, U = T>(x: T, y?: U): T => x; const g = async (this: Foo, x: number = 1) => { for (const k in x) {} for (const [k, v] of entries()) {} do { x++ } while (x < 10); };",
    "switch (x) { case 1: { break; } default: { debugger; } } try { throw new Error('x'); } catch (e: unknown) { if (e instanceof Error) {} } finally {} with (obj) { a = 1; } label: for (;;) { continue label; }",
    "const { a: { b = 1 } = {}, ...rest }: P = obj; const [x = 1, , ...xs]: T = arr; (a, b) => ({ a, b }); ({ a, ...b } = obj); [a, ...b] = arr;",
    "namespace A.B { export type T = number; const x = 1; } module 'foo' { export const y = 2; } abstract class D { abstract m(): void; }",
    "enum E { A = 1, B = 'x', C = A + 1 } const enum CE { X }", "<T>value; value!; <const>[1, 2] as const; (a satisfies B)?.c; new Map<string, number>()?.size; tag<string>`hello ${name} world`;",
    "if (a) b; else if (c) d; else e; while (x--) {} for (let i = 0; i < 10; ++i) {} return;",
    "let r = /a+b/gi; let n = 123_456n; let s = '\u{1f600}\n\u0041'; let t = `a${1 + 2}b${`c${3}`}d`;",
    "let a = 1, b = 2, c: number = 3, d; var e = 4; const {x, y: z, ...w} = obj, [p, , q = 5] = arr;",
    "export const a = 1, b = 2; export let c: string; export { a as default, b as c }; export default 42; export default class {}; export default function() {}",
    "import d, * as ns from 'm'; import * as n2 from 'm2'; import {} from 'm3'; import 'side'; import d2, { a as b, c } from 'm4' with { type: 'json', resolution-mode: 'import' };",
    "type T1 = string & number | boolean & keyof any; type T2 = [a: string, b?: number, ...c: boolean[]]; type T3 = readonly [number, ...string[]];",
    "type T4 = -readonly [+readonly T[keyof T]?: unknown]; type T5 = { -readonly [K in keyof T]-?: T[K] | undefined };",
    "type F = (new (x: number) => Foo) & (<T>(a: T) => T extends infer R ? R : never); type G = abstract new () => Foo;",
    "type H = typeof import('./foo').Bar<string> & import('foo', { with: { type: 'json' } }).T<1, 2>;",
    "class Outer { static { this.x = 1; } field = () => { this.x; super.toString(); }; #m() {} get #g() { return 1; } static #s = 2; }",
    "const o = { a: 1, b, ['c' + d]: 2, m(x: number): void {}, async am() {}, *gen() { yield 1; }, async *ag() {}, get x() { return 1; }, set x(v: number) {}, __proto__: null, ...other };",
    "a = b ? c : d; a ??= b; a &&= c; a ||= d; a >>= 2; a >>>= 1; a **= 2; ++a; b--; !a; ~b; typeof a; void b; delete o.k; new.target; import.meta.url;",
    "const jsx1 = <div a=\"b\" {...props}><span>{child}</span><Foo<T> bar={1} /><>frag</><ns:name ns:attr=\"v\" /></div>;",
    "const jsx2 = <T,>(x: T) => <div>{/* comment */}{items.map((i: number) => <b key={i}>{i}</b>)}</div>;",
    "using res = open(); await using ares = aopen(); { using inner = open2(); } for (using x of xs) {}",
    "function* gen<T>(a: T): Generator<T, void, T> { const r = yield a; yield* [a]; return; } async function af() { await 1; for await (const x of xs) {} }",
    "const f = function named<T>(this: C, ...args: any[]): any { return this; }; const cls = class Named extends Base { m() {} };",
    "let u: undefined | null | void | never | any | unknown | bigint | symbol | object | true | false | 123 | 'lit' | typeof x.y = null;",
    "const big = 0xFF_FF + 0b1010 + 0o777 + 1.5e-3; let re = /[a-z\u{1F600}]/u; label1: { break label1; }",
    "abstract class A<T> { protected abstract readonly p: T; public m?(): T; private static s<T>(a: T): T { return a; } }",
    "export namespace N { export const a = 1; export type B = string; export interface C {} export function f() {} } export module M { export let z = 0; }",
    "declare function sig(a: string): void; declare class DC { p: number; m(): void; } declare enum DE { A, B }",
    "const t1 = a as b as c; const t2 = <A><B>c; const t3 = (a as B)!; const t4 = f<string>(a); const t5 = new C<number>(x);",
    "let seq = (1, 2, 3); let spread = [...a, ...b]; let call = fn(a, ...args); let cons = new C(a, ...b);",
    "type Cond<T> = T extends U ? T extends V ? 1 : 2 : 3; type Infer2<T> = T extends (...a: any[]) => infer R ? R : never;",
  ]
}

///|
test "push_children matches Tree child order on rich TS and TSX sources" {
  for src in rich_sources() {
    let bytes = @utf8.encode(src)
    let source = @source.SourceText(
      bytes,
      file_id=@source.FileId::from_index(0).unwrap(),
    )
    for
      lang in [
        @ast.Lang::TypeScript,
        @ast.Lang::Tsx,
        @ast.Lang::JavaScript,
        @ast.Lang::Jsx,
      ] {
      let parsed = @parser.parse(source, lang~, tokens=true)
      check_push_children_tree(parsed.tree)
      let parsed_no_tokens = @parser.parse(source, lang~, tokens=false)
      check_push_children_tree(parsed_no_tokens.tree)
    }
  }
}
