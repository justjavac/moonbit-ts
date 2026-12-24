declare const buildLabel: string;

export function describe(value: string): string;
export function describe(value: number): string;
export function describe(value: string | number): string {
  return `item ${value}`;
}

console.log(describe(42));
