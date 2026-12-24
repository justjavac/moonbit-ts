const tag: `order-${number}` = `order-${7}`;
const data: typeof import('compile-time-only', { with: { 'resolution-mode': 'import' } }).Useful = 42;
console.log(tag, data);
