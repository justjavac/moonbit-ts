const label = "echo";

class Base {
  get version() { return 1; }
}

class Counter extends Base {
  #value = 0;
  constructor(initial = 0) {
    super();
    this.#value = initial;
  }
  get value() { return this.#value; }
  set value(value) { this.#value = value; }
  increment(step = 1) {
    this.#value += step;
    return this.#value;
  }
  async update(read) {
    const value = await read();
    this.#value = value;
    return value;
  }
  *values() { yield this.#value; yield* [1, 2]; }
  static async *stream(read) { yield await read(); }
  [label](value) { return value; }
  #read() { return () => super.version; }
}
