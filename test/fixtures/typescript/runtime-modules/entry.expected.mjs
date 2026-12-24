import "./import-effect.mjs";
import { value } from "./values.mjs";
export {} from "./export-effect.mjs";

export const result = value;
console.log("body", result);
