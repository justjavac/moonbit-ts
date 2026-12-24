function first<T>(value: T): T extends readonly unknown[] ? T[number] : T {
  return (Array.isArray(value) ? value[0] : value) as T extends readonly unknown[]
    ? T[number]
    : T;
}

const unboxed: { value: number } extends { value: infer Item } ? Item : never = 42;
console.log(first([1, 2]), first('text'), unboxed);
