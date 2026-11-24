// mbts print examples/module-expressions.module.js --source-phase yuku-v1 --deferred-imports tc39-v1 --import-assertions legacy-2021
import source compiled from "./module.wasm";
import defer * as lazy from "./lazy.js" with { type: "javascript" };
import data from "./data.json" assert { type: "json" };

export { compiled, lazy, data };
export async function load(name) {
  const module = await import.source(name, { with: { type: "webassembly" } });
  return import.defer(name);
}
export default import.meta;
