// The registry shares formatting between sync and async callers.
import defaults from "./defaults.json" with { type: "json" };
import { normalize, publish } from "./format.mjs";

const letters = /[[a-z]--[aeiou]]/v;
const quoted = /(?<quote>["']).*?\k<quote>/u;

export class Index extends Map {
  #generation = 0;
  #format = (key, item) => `${key}：${item?.value ?? "缺失"}`;

  static {
    /* The default prefix is evaluated by the outer arrow. */
    this.formatter = ({ prefix = defaults.prefix } = {}) =>
      (key) => `${prefix}${key}`;
  }

  constructor(entries = [], ...options) {
    super(entries);
    this.options = options;
  }

  get generation() {
    return this.#generation;
  }

  async *read(input, { limit = 3, ...settings } = {}) {
    try {
      for await (const [key, ...rest] of input) {
        if (!letters.test(key)) continue;
        const [head, , fallback = null] = rest;
        const value = await normalize(head ?? fallback, settings);
        this.set(key, { value, ...settings });
        this.#generation += 1;
        yield this.#format(key, this.get(key));
        if (this.#generation >= limit) break;
      }
    } catch ({ message = "invalid input" }) {
      yield message;
    } finally {
      publish(this.size);
    }
  }
}

export function select(index, candidates, options = {}) {
  let value = null;
  scan: for (const [key, { enabled = true, fallback } = {}] of candidates) {
    const item = index.get(key);
    if (!enabled || !(key in options)) continue scan;
    switch (typeof item) {
      case "string":
        value = quoted.exec(item)?.groups?.quote ?? fallback;
        break scan;
      case "object":
        value ??= item?.value ?? fallback;
        break;
      default:
        continue scan;
    }
  }
  return { value, ...options, [Index.formatter()(value)]: value };
}

export const start = async ({ id, ...settings }) => {
  const registry = new Index();
  let count = 0;
  do {
    count++;
  } while (count < 2 && !registry.size);
  const { default: data } = await import("./data.json", {
    with: { type: "json" },
  });
  return [id, data, ...registry.options, settings];
};

export const url = import.meta.url;
