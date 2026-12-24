// This module exercises native parsing and printing of variable annotations.
export const source: model.Contact = record;
export const { name }: model.Identity = source;
export let fallback: model.default;

let count: number = 0;
let ready: boolean = false;
let pending: unknown = undefined;
let cached: cache.Layer.Entry = source;

for (let index: number = 0; index < 2; index++) {
  count += index;
}

for (const item: model.Contact of contacts) {
  ready = publish(item);
}

export const result: model.Result = { name, count, ready, cached, pending };
