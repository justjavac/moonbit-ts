// Complete standard module: parsing and printing do not resolve these specifiers.
import value, { named as local } from "module" with { type: "json" };
import * as namespace from "namespace" with {};
export { value, local as renamed };
export { remote as forwarded } from "other";
export * as tools from "tools";
export default function () {
  return import("dynamic", { with: { type: "json" } });
}
export class Example extends Base {
  field = import.meta;
  static { import("static"); }
  method() { return () => import(super.value); }
}
export async function load(input) { return await import(input); }
function* stream(input) { yield import(input); }
const target = () => namespace;
