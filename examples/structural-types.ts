export let point: readonly [x: number, y: number, label?: string];
export let matching: [boolean, ...values: readonly number[]];

export let entries: {
  readonly name: string;
  get size(): number;
  map<T>(value: T): { readonly value: T };
  [entry: string]: unknown;
};

export let factory: {
  <T>(value: T): { value: T };
  new (name: string): { name: string };
};

export let build: abstract new (name: string) => { readonly name: string };
export let rename: Promise<<T>(value: T, label: string) => [value: T, label: string]>;

export function inspect<T>(
  this: { value: T },
  input: T | null,
): input is T {
  return input !== null;
}

export function verify(value: unknown): asserts value is string {
  if (typeof value !== "string") throw new TypeError("expected a string");
}

export let inspection: typeof inspect<string>;
