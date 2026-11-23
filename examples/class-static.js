class Registry extends Base {
  #value = 0;
  static #cache;

  get #stored() {
    return this.#value;
  }

  set #stored(value) {
    this.#value = value;
  }

  static {
    this.#cache = super.initialValue;
    this.create = () => new this();
  }

  static {
    const entries = [1, 2, 3];
    for (const entry of entries) {
      this.#cache += entry;
    }
  }

  read() {
    return this.#stored;
  }
}
