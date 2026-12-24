const events: string[] = [];

abstract class Counter<T> {
  declare compileOnly: T;
  abstract label(): string;
  protected value!: number;
  readonly init: number = (events.push('field'), 1);
  static readonly result: number = (events.push('static'), 0);

  constructor(x: number);
  constructor(x: number) {
    events.push('constructor');
    this.value = x;
  }

  set(n: number): void {
    this.value = n;
  }

  read<U>(fallback: U): number | U {
    return this.value ?? fallback;
  }
}

class Item extends Counter<string> {
  override label(): string {
    return 'count';
  }
}

const item = new Item(42);
console.log(events.join(','), item.label(), item.read(null));
