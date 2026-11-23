// Parse and print this source with the native mbts executable.
class Counter extends Base {
  #count = 0;
  static #latest = 0;

  constructor(value = () => super.value) {
    super(value());
  }

  get count() { return this.#count; }
  set count(value) { this.#count = value; }

  static {
    this.#latest = super.value;
    this.target = () => new.target;
  }

  static /* A newline before async remains before the method prefix.
  */ async load(value = 1) {
    return await value;
  }

  *values() { yield this.#count; }
  async *updates() { yield await this.#count; }
}

for (let value = class {
  [key in properties] = key in properties;
  contains(value = key in properties) { return value in properties; }
  static { this.valid = key in properties; }
};;) {
  break;
}

async function create() {
  return class extends (await Parent) {
    [await key] = () => new.target;
  };
}
