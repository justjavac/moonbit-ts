// Native module syntax input; imports are not loaded or executed by parse/print.
export const { name: title = 'MoonBit', ...rest } = metadata;
export async function* entries(input) {
  for await (const value of input) yield value;
}
export class Counter {
  #value = 0;
  increment() { return ++this.#value; }
}
export { title as displayName };
export { default as data } from './data.json' with { type: 'json' };
export * as utilities from './utilities.js' with {};
export default class {
  static create() { return new Counter(); }
}
