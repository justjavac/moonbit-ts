const result: {
  -readonly [K in keyof { readonly original: number } as 'value']-?: { readonly original: number }[K];
} = { value: 42 };

const options: { +readonly [K in 'count']+?: number } = { count: 2 };
console.log(result.value + (options.count ?? 0));
