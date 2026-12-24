import type { Missing } from "./unavailable.mjs";
import { type Hidden } from "./import-effect.mjs";
import { type TypeOfValue, value } from "./values.mjs";
export { type Hidden as Public } from "./export-effect.mjs";
export type * from "./unavailable.mjs";

export const result: TypeOfValue = value;
console.log("body", result);
