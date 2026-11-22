const object = {
  get value() { return super.value; },
  set value({ x } = { x: 1 }) { super.value = x; },
  method(x = super.value, ...rest) {
    const lexical = () => super.method(x);
    return [lexical, rest, new.target];
  },
  async load(x) { return await super.load(x); },
  *values() { yield super.value; yield* super.values; },
  async *stream(x) { yield await super.load(x); },
  [key]() { return new super.Factory(); },
  async() { return super.async; }
};
